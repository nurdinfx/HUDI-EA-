//+------------------------------------------------------------------+
//|                                          HudiGoldScalper.mq5    |
//|                              Copyright 2024, Hudi-Soft          |
//|                             https://www.hudi-soft.com           |
//+------------------------------------------------------------------+
//
//  PROJECT  : Hudi Gold Scalper EA
//  VERSION  : 1.3.0  (Trend-Riding, Break-Even, Trailing & % Basket)
//  PLATFORM : MetaTrader 5
//  SYMBOL   : XAUUSD (Gold)
//  STRATEGY : Scalping + Controlled Grid + Trend Continuation
//  AUTHOR   : Hudi-Soft Development Team
//
//  v1.3 REVISIONS (all v1.2 risk protections preserved):
//    1. Percentage-Based Basket TP/SL (UsePctBasketTPSL=true) so spread
//       on large demo/live accounts never triggers instant USD stops
//    2. Break-Even & ATR Trailing Stop (locks "blue" profit and trails)
//    3. Trend-Continuation Re-Entry after profitable close (with
//       anti-churn cooldown so spread is not burned on the same tick)
//    4. Post-SL Cooldown & Risk Reduction (pauses N bars after a loss
//       and reduces risk factor — anti-martingale, never increases lot)
//
//  DISCLAIMER: Past performance does NOT indicate future results.
//  This EA does NOT guarantee profits. Demo-test thoroughly first.
//+------------------------------------------------------------------+

#property copyright "Copyright 2024, Hudi-Soft"
#property link      "https://www.hudi-soft.com"
#property version   "1.30"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\SymbolInfo.mqh>
#include <Trade\AccountInfo.mqh>

//====================================================================
//  SECTION 1 ─ INPUT PARAMETERS
//====================================================================

//── General ─────────────────────────────────────────────────────────
input group "=== GENERAL SETTINGS ==="
input int      MagicNumber        = 20240101;   // Unique EA identifier
input string   EA_Comment         = "HudiGS";   // Order comment prefix
input bool     EnableLiveTrading  = false;       // Allow live account trading
input bool     VerboseLogging     = true;        // Detailed journal logs

//── Strategy / Timeframes ───────────────────────────────────────────
input group "=== STRATEGY SETTINGS ==="
input ENUM_TIMEFRAMES EntryTimeframe   = PERIOD_M5;   // Entry signal timeframe
input ENUM_TIMEFRAMES TrendTimeframe   = PERIOD_M15;  // Trend confirmation timeframe
input int             EMA_Fast        = 9;            // Fast EMA period
input int             EMA_Slow        = 21;           // Slow EMA period
input int             RSI_Period      = 14;           // RSI period
input int             RSI_OB          = 70;           // RSI overbought (avoid buy above)
input int             RSI_OS          = 30;           // RSI oversold (avoid sell below)
input int             ATR_Period      = 14;           // ATR period

//── Lot Sizing ───────────────────────────────────────────────────────
input group "=== LOT SIZING ==="
input bool   UseFixedLot         = false;        // true=fixed lot, false=risk-based
input double FixedLot            = 0.01;         // Fixed lot size (only if UseFixedLot=true)
input double RiskPerBasketPct    = 2.0;          // Total % of equity risked across entire basket

//── Take Profit / Stop Loss ─────────────────────────────────────────
input group "=== TP / SL (ATR & BASKET) ==="
input double ATR_SL_Multiplier   = 1.5;          // SL = ATR * multiplier
input double ATR_TP_Multiplier   = 2.5;          // TP = ATR * multiplier
input bool   UsePctBasketTPSL    = true;         // true=% of equity, false=fixed USD
input double BasketTP_Pct        = 1.5;          // Basket TP (% of equity)
input double BasketSL_Pct        = -1.0;         // Basket SL (% of equity, negative)
input double BasketTP_USD        = 3.0;          // Basket TP in USD (if UsePctBasketTPSL=false)
input double BasketSL_USD        = -2.0;         // Basket SL in USD (if UsePctBasketTPSL=false)

//── Break-Even, Trailing & Trend Continuation ───────────────────────
input group "=== PROFIT LOCK & TREND CONTINUATION ==="
input bool   EnableBreakEven         = true;     // Move SL to Break-Even on profit
input double BE_TriggerATR           = 0.6;      // Profit >= ATR * X triggers Break-Even
input double BE_LockATR              = 0.1;      // Lock ATR * X above/below entry at BE
input bool   EnableTrailing          = true;     // Enable ATR Trailing Stop
input double TrailStartATR           = 0.8;      // Start trailing when profit >= ATR * X
input double TrailDistATR            = 0.6;      // Trailing SL distance = ATR * X
input bool   EnableTrendContinuation = true;     // Allow re-entry after profitable close
input int    ReentryCooldownSec      = 15;       // Min seconds between TP close & re-entry
input int    CooldownBarsAfterSL     = 3;        // Pause N EntryTimeframe bars after SL
input double PostSL_RiskFactor       = 1.0;      // Risk multiplier after loss (0.5 = halve risk)

//── Burst / Account-Flip Mode (OFF by default - High Risk) ───────────
input group "=== BURST MODE (HIGH RISK - OPT-IN ONLY) ==="
input bool   EnableBurstMode          = false;    // Enable multi-order burst stacking
input int    BurstOrderCount          = 5;        // Orders per burst (1-10)
input double BurstLotPerOrder         = 0.01;     // Fixed lot per burst order
input bool   BurstAutoScaleLot        = true;     // Auto-scale lot as equity grows
input double BurstScalePer100USD      = 0.05;     // Lot per order per $100 equity
input bool   BurstUsePctTP            = true;     // true=% of equity TP, false=USD TP
input double BurstTP_Pct              = 40.0;     // Close all burst orders at +X% equity
input double BurstSL_Pct              = -50.0;    // Close all burst orders at -X% equity
input double BurstTP_USD              = 5.0;      // Burst TP in USD (if BurstUsePctTP=false)
input double BurstSL_USD              = -5.0;     // Burst SL in USD (if BurstUsePctTP=false)
input double BurstSL_ATR              = 2.0;      // Per-order SL (ATR mult, 0=none)
input double BurstTP_ATR              = 4.0;      // Per-order TP (ATR mult, 0=none)
input double BurstWinLotMultiplier    = 2.0;      // Multiply lot after each WIN cycle (1.0=no scale)
input int    BurstMaxWinSteps         = 4;        // Max progressive steps before lot resets (safety)
input bool   BurstInstantReentry      = true;     // Re-open immediately after TP in same direction (no re-analysis)
input bool   BurstStopAtTargetRR      = false;    // Stop chaining once 1:2 RR Target TP price is reached
input bool   CloseAllSymbolPositions  = true;     // Close ALL symbol positions (any magic) — prevents "magic mismatch" stuck trades

//── Grid Trading ─────────────────────────────────────────────────────
input group "=== GRID SETTINGS ==="
input bool   EnableGrid               = false;    // Enable grid (OFF by default)
input int    MaxGridPositions         = 2;        // Global max open positions (BUY+SELL combined)
input int    MaxPositionsPerDirection = 2;        // Max open positions per direction (BUY or SELL)
input double GridATR_Multiplier       = 1.0;      // Grid spacing = ATR * multiplier
input bool   UseFixedGridLot          = true;     // All grid lots equal calculated lot
input double GridLotMultiplier        = 1.0;      // Lot multiplier (must be <= 1.0, no martingale)

//── Risk Management ──────────────────────────────────────────────────
input group "=== RISK MANAGEMENT ==="
input double DailyLossLimitPct   = 10.0;           // Max daily loss (% of day-start balance)
input double DailyDrawdownPct    = 3.0;           // Max intraday drawdown (% from day-peak equity)
input double MaxDrawdownPct      = 20.0;           // Max account drawdown (% from account-peak equity)
input int    MaxSpreadPoints     = 50;            // Max allowed spread (points)
input int    MaxSlippage         = 30;            // Max slippage (points)
input double MinFreeMarginPct    = 20.0;          // Reject if free margin < X% of equity
input int    CloseRetryCount     = 3;             // Max retries for failed position close
input int    CloseRetryDelayMs   = 150;           // Delay between close retries (ms)

//── Equity Protection ────────────────────────────────────────────────
input group "=== EQUITY PROTECTION ==="
input double EquityStopPct       = 90.0;          // Emergency close if equity < X% of balance

//── Dashboard ────────────────────────────────────────────────────────
input group "=== DASHBOARD ==="
input bool   ShowDashboard       = true;          // Show on-chart dashboard
input int    DashX               = 10;            // Dashboard X position (pixels)
input int    DashY               = 30;            // Dashboard Y position (pixels)
input color  DashBG              = C'20,20,30';   // Background colour
input color  DashFG              = clrWhite;      // Text colour
input color  DashProfit          = clrLimeGreen;  // Profit colour
input color  DashLoss            = clrTomato;     // Loss colour
input color  DashWarning         = clrOrange;     // Warning colour

//── Persistence File ─────────────────────────────────────────────────
input group "=== PERSISTENCE ==="
input string PersistFile         = "HudiGS_State.bin"; // Daily/account state save file

//====================================================================
//  SECTION 2 ─ GLOBAL STATE
//====================================================================

CTrade         Trade;
CPositionInfo  PosInfo;
CAccountInfo   AccInfo;

//── Indicator handles ───────────────────────────────────────────────
int hEMA_Fast_M5  = INVALID_HANDLE;
int hEMA_Slow_M5  = INVALID_HANDLE;
int hRSI_M5       = INVALID_HANDLE;
int hATR_M5       = INVALID_HANDLE;
int hEMA_Fast_M15 = INVALID_HANDLE;
int hEMA_Slow_M15 = INVALID_HANDLE;
int hADX_M5       = INVALID_HANDLE;

//── Daily & Account Reference State (persisted) ─────────────────────
double   gDayStartBalance      = 0;
double   gDayStartEquity       = 0;
double   gDayPeakEquity        = 0;
double   gAccountPeakEquity    = 0;
double   gDailyRealizedPL      = 0;
datetime gLastDayDate          = 0;

//── Session performance stats (persisted) ───────────────────────────
int    gTotalTrades            = 0;
int    gWinTrades              = 0;
int    gLossTrades             = 0;
double gGrossProfit            = 0;
double gGrossLoss              = 0;
double gMaxDrawdownObserved    = 0;

//── Emergency stop (persisted until explicit user reset) ────────────
bool gEmergencyStop            = false;

//── Cooldown & Post-SL Risk Reduction ───────────────────────────────
int      gConsecutiveLosses    = 0;
datetime gCooldownUntilTime    = 0;
datetime gLastTPCloseTime      = 0;

//── Deal deduplication array ────────────────────────────────────────
ulong gProcessedDeals[];

//── Duplicate-entry guards ───────────────────────────────────────────
datetime gLastBuyBarTime       = 0;
datetime gLastSellBarTime      = 0;
datetime gLastGridBuyBarTime   = 0;
datetime gLastGridSellBarTime  = 0;

//── Tick spread sample ───────────────────────────────────────────────
double gCurrentSpread          = 0;

//── Dashboard object prefix ──────────────────────────────────────────
const string DASH_PFX  = "HudiDash_";
const string BTN_ESTOP = "HudiDash_BtnEStop";

//── Entry bar gate ───────────────────────────────────────────────────
datetime gLastEntryBar = 0;

//── Burst Progressive Lot State ──────────────────────────────────────
double   gBurstCurrentLot          = 0.0;    // 0 = use base lot; grows after each win
int      gBurstWinStreak           = 0;      // consecutive winning burst cycles
bool     gBurstCycleCounted        = false;  // ensure 5-order close counts as 1 cycle
int      gLastBurstDir             = 0;      // +1 = BUY, -1 = SELL
int      gBurstPendingDir          = 0;      // pending instant re-entry direction after TP
double   gBurstTargetPrice         = 0.0;    // 1:2 RR Target TP price for current setup
double   gBurstStopPrice           = 0.0;    // initial SL price for current setup

//====================================================================
//  SECTION 3 ─ UTILITY HELPERS
//====================================================================

void Log(string msg)
{
   if(VerboseLogging)
      PrintFormat("[HudiGS] %s", msg);
}

int LotDecimals()
{
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step >= 1.0)   return 0;
   if(step >= 0.1)   return 1;
   if(step >= 0.01)  return 2;
   if(step >= 0.001) return 3;
   return 2;
}

double NormLot(double lot)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(lotStep <= 0) lotStep = 0.01;
   lot = MathFloor(lot / lotStep) * lotStep;
   lot = MathMax(lot, minLot);
   lot = MathMin(lot, maxLot);
   return NormalizeDouble(lot, LotDecimals());
}

bool IsSameDay(datetime t1, datetime t2)
{
   if(t1 <= 0 || t2 <= 0) return false;
   MqlDateTime dt1, dt2;
   TimeToStruct(t1, dt1);
   TimeToStruct(t2, dt2);
   return (dt1.day == dt2.day && dt1.mon == dt2.mon && dt1.year == dt2.year);
}

//====================================================================
//  SECTION 4 ─ PERSISTENCE (Daily Risk State + Account Peak + Lock)
//====================================================================

struct DailyState
{
   long     accountLogin;
   datetime dayDate;
   double   dayStartBalance;
   double   dayStartEquity;
   double   dayPeakEquity;
   double   accountPeakEquity;
   double   dailyRealizedPL;
   double   maxDrawdownObserved;
   int      totalTrades;
   int      winTrades;
   int      lossTrades;
   double   grossProfit;
   double   grossLoss;
   bool     emergencyStop;
   int      consecutiveLosses;
};

void SaveDailyState()
{
   DailyState ds;
   ds.accountLogin        = AccountInfoInteger(ACCOUNT_LOGIN);
   ds.dayDate             = gLastDayDate;
   ds.dayStartBalance     = gDayStartBalance;
   ds.dayStartEquity      = gDayStartEquity;
   ds.dayPeakEquity       = gDayPeakEquity;
   ds.accountPeakEquity   = gAccountPeakEquity;
   ds.dailyRealizedPL     = gDailyRealizedPL;
   ds.maxDrawdownObserved = gMaxDrawdownObserved;
   ds.totalTrades         = gTotalTrades;
   ds.winTrades           = gWinTrades;
   ds.lossTrades          = gLossTrades;
   ds.grossProfit         = gGrossProfit;
   ds.grossLoss           = gGrossLoss;
   ds.emergencyStop       = gEmergencyStop;
   ds.consecutiveLosses   = gConsecutiveLosses;

   int fh = FileOpen(PersistFile, FILE_WRITE | FILE_BIN | FILE_COMMON);
   if(fh != INVALID_HANDLE)
   {
      FileWriteStruct(fh, ds);
      FileClose(fh);
   }
   else
      Log(StringFormat("SaveDailyState: cannot open file '%s' (err %d)", PersistFile, GetLastError()));
}

void LoadDailyState()
{
   int fh = FileOpen(PersistFile, FILE_READ | FILE_BIN | FILE_COMMON);
   if(fh == INVALID_HANDLE) return;

   DailyState ds;
   if(FileReadStruct(fh, ds))
   {
      if(ds.accountLogin != AccountInfoInteger(ACCOUNT_LOGIN))
      {
         Log(StringFormat("Saved state belongs to another account (%I64d) — starting fresh for %I64d.",
                          ds.accountLogin, AccountInfoInteger(ACCOUNT_LOGIN)));
         FileClose(fh);
         return;
      }
      gAccountPeakEquity   = MathMax(ds.accountPeakEquity, AccountInfoDouble(ACCOUNT_EQUITY));
      gMaxDrawdownObserved = ds.maxDrawdownObserved;
      gTotalTrades         = ds.totalTrades;
      gWinTrades           = ds.winTrades;
      gLossTrades          = ds.lossTrades;
      gGrossProfit         = ds.grossProfit;
      gGrossLoss           = ds.grossLoss;
      gEmergencyStop       = ds.emergencyStop;
      gConsecutiveLosses   = ds.consecutiveLosses;

      if(IsSameDay(TimeCurrent(), ds.dayDate))
      {
         gLastDayDate     = ds.dayDate;
         gDayStartBalance = ds.dayStartBalance;
         gDayStartEquity  = ds.dayStartEquity;
         gDayPeakEquity   = MathMax(ds.dayPeakEquity, AccountInfoDouble(ACCOUNT_EQUITY));
         gDailyRealizedPL = ds.dailyRealizedPL;
         Log("Daily & account state restored from file.");
      }
      else
      {
         Log("Saved daily state is from a previous day — daily counters reset; account peak & lock preserved.");
      }
   }
   FileClose(fh);
}

void CheckNewDay()
{
   bool newDay = (gLastDayDate == 0 || !IsSameDay(TimeCurrent(), gLastDayDate));

   if(newDay)
   {
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      gLastDayDate     = TimeCurrent();
      gDayStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      gDayStartEquity  = eq;
      gDayPeakEquity   = eq;
      if(gAccountPeakEquity < eq) gAccountPeakEquity = eq;
      gDailyRealizedPL = 0;
      SaveDailyState();
      Log(StringFormat("New trading day started. DayStartBal=%.2f DayStartEq=%.2f AcctPeakEq=%.2f",
                       gDayStartBalance, gDayStartEquity, gAccountPeakEquity));
   }
}

//====================================================================
//  SECTION 5 ─ INDICATOR ACCESS
//====================================================================

bool InitIndicators()
{
   // Precision Trend-Pullback Strategy indicators:
   //   M5  (EntryTimeframe): EMA 20, EMA 50, RSI 14, ADX 14, ATR
   //   M15 (TrendTimeframe): EMA 50, EMA 200
   hEMA_Fast_M5  = iMA(_Symbol, EntryTimeframe,  20,  0, MODE_EMA, PRICE_CLOSE);
   hEMA_Slow_M5  = iMA(_Symbol, EntryTimeframe,  50,  0, MODE_EMA, PRICE_CLOSE);
   hRSI_M5       = iRSI(_Symbol, EntryTimeframe, 14,     PRICE_CLOSE);
   hATR_M5       = iATR(_Symbol, EntryTimeframe, ATR_Period);
   hEMA_Fast_M15 = iMA(_Symbol, TrendTimeframe,  50,  0, MODE_EMA, PRICE_CLOSE);
   hEMA_Slow_M15 = iMA(_Symbol, TrendTimeframe,  200, 0, MODE_EMA, PRICE_CLOSE);
   hADX_M5       = iADX(_Symbol, EntryTimeframe, 14);

   if(hEMA_Fast_M5  == INVALID_HANDLE || hEMA_Slow_M5  == INVALID_HANDLE ||
      hRSI_M5       == INVALID_HANDLE || hATR_M5       == INVALID_HANDLE ||
      hEMA_Fast_M15 == INVALID_HANDLE || hEMA_Slow_M15 == INVALID_HANDLE ||
      hADX_M5       == INVALID_HANDLE)
   {
      Print("[HudiGS] CRITICAL: Failed to create indicator handles. Error: ", GetLastError());
      return false;
   }
   return true;
}

void ReleaseIndicators()
{
   if(hEMA_Fast_M5  != INVALID_HANDLE) { IndicatorRelease(hEMA_Fast_M5);  hEMA_Fast_M5  = INVALID_HANDLE; }
   if(hEMA_Slow_M5  != INVALID_HANDLE) { IndicatorRelease(hEMA_Slow_M5);  hEMA_Slow_M5  = INVALID_HANDLE; }
   if(hRSI_M5       != INVALID_HANDLE) { IndicatorRelease(hRSI_M5);       hRSI_M5       = INVALID_HANDLE; }
   if(hATR_M5       != INVALID_HANDLE) { IndicatorRelease(hATR_M5);       hATR_M5       = INVALID_HANDLE; }
   if(hEMA_Fast_M15 != INVALID_HANDLE) { IndicatorRelease(hEMA_Fast_M15); hEMA_Fast_M15 = INVALID_HANDLE; }
   if(hEMA_Slow_M15 != INVALID_HANDLE) { IndicatorRelease(hEMA_Slow_M15); hEMA_Slow_M15 = INVALID_HANDLE; }
   if(hADX_M5       != INVALID_HANDLE) { IndicatorRelease(hADX_M5);       hADX_M5       = INVALID_HANDLE; }
}

double GetBuffer(int handle, int shift = 1, int buffer = 0)
{
   double arr[];
   ArraySetAsSeries(arr, true);
   if(CopyBuffer(handle, buffer, 0, shift + 1, arr) < shift + 1)
      return EMPTY_VALUE;
   return arr[shift];
}

//====================================================================
//  SECTION 6 ─ MARKET ANALYSIS ENGINE
//====================================================================

struct MarketSignal
{
   bool   bullishM5;
   bool   bearishM5;
   bool   bullishM15;
   bool   bearishM15;
   double ema_fast;
   double ema_slow;
   double rsi;
   double atr;
   bool   valid;
};

MarketSignal AnalyseMarket()
{
   MarketSignal s;
   ZeroMemory(s);

   // Closed-candle (shift = 1) indicator values ONLY — never unfinished candle
   double ema20_M5   = GetBuffer(hEMA_Fast_M5,  1, 0);
   double ema50_M5   = GetBuffer(hEMA_Slow_M5,  1, 0);
   double rsi        = GetBuffer(hRSI_M5,       1, 0);
   double atr        = GetBuffer(hATR_M5,       1, 0);
   double ema50_M15  = GetBuffer(hEMA_Fast_M15, 1, 0);
   double ema200_M15 = GetBuffer(hEMA_Slow_M15, 1, 0);
   double adx        = GetBuffer(hADX_M5,       1, 0);
   double plusDI     = GetBuffer(hADX_M5,       1, 1);
   double minusDI    = GetBuffer(hADX_M5,       1, 2);

   if(ema20_M5  == EMPTY_VALUE || ema50_M5   == EMPTY_VALUE ||
      rsi       == EMPTY_VALUE || atr        == EMPTY_VALUE ||
      ema50_M15 == EMPTY_VALUE || ema200_M15 == EMPTY_VALUE ||
      adx       == EMPTY_VALUE || plusDI     == EMPTY_VALUE ||
      minusDI   == EMPTY_VALUE)
   {
      Log("Indicators not ready yet (insufficient history).");
      return s;
   }

   if(atr <= 0.0)
   {
      Log("ATR is zero — skipping signal.");
      return s;
   }

   s.ema_fast = ema20_M5;
   s.ema_slow = ema50_M5;
   s.rsi      = rsi;
   s.atr      = atr;
   s.valid    = true;

   // 1. Trend Detection (M15): EMA 50 vs EMA 200 with minimum trend separation
   bool clearTrendM15 = (MathAbs(ema50_M15 - ema200_M15) >= atr * 0.10);
   s.bullishM15 = clearTrendM15 && (ema50_M15 > ema200_M15);
   s.bearishM15 = clearTrendM15 && (ema50_M15 < ema200_M15);

   // 2. Entry Confirmation (M5 closed candle bar 1, pullback on bar 1 or bar 2): EMA 20/50 zone + Rejection Candle
   double open1  = iOpen(_Symbol,  EntryTimeframe, 1);
   double high1  = iHigh(_Symbol,  EntryTimeframe, 1);
   double low1   = iLow(_Symbol,   EntryTimeframe, 1);
   double close1 = iClose(_Symbol, EntryTimeframe, 1);
   double high2  = iHigh(_Symbol,  EntryTimeframe, 2);
   double low2   = iLow(_Symbol,   EntryTimeframe, 2);
   double range1 = high1 - low1;
   if(range1 <= 0.0) return s;

   // 3. Momentum Filters: ADX >= 20 confirms trend/volatility strength; RSI confirms non-exhausted direction
   //    (Do not require M5 +DI/-DI cross on pullback candle since DI lags the pullback reversal)
   bool adxTrendOK   = (adx >= 20.0);
   bool bullMomentum = adxTrendOK && (rsi > 40.0 && rsi < (double)RSI_OB);
   bool bearMomentum = adxTrendOK && (rsi > (double)RSI_OS && rsi < 60.0);

   // BUY: M5 EMA 20 > EMA 50, price pulled back into/near EMA zone, bullish rejection candle closes above EMA 20
   bool bullPullback  = (ema20_M5 > ema50_M5) &&
                        ((low1 <= ema20_M5 + atr * 0.25 && low1 >= ema50_M5 - atr * 0.75) ||
                         (low2 <= ema20_M5 + atr * 0.25 && low2 >= ema50_M5 - atr * 0.75));
   bool bullRejection = (close1 > open1) && (close1 > ema20_M5) && ((close1 - low1) >= range1 * 0.50);
   s.bullishM5 = bullPullback && bullRejection && bullMomentum;

   // SELL: M5 EMA 20 < EMA 50, price pulled back into/near EMA zone, bearish rejection candle closes below EMA 20
   bool bearPullback  = (ema20_M5 < ema50_M5) &&
                        ((high1 >= ema20_M5 - atr * 0.25 && high1 <= ema50_M5 + atr * 0.75) ||
                         (high2 >= ema20_M5 - atr * 0.25 && high2 <= ema50_M5 + atr * 0.75));
   bool bearRejection = (close1 < open1) && (close1 < ema20_M5) && ((high1 - close1) >= range1 * 0.50);
   s.bearishM5 = bearPullback && bearRejection && bearMomentum;

   static datetime lastDiagBar = 0;
   datetime curM5Bar = iTime(_Symbol, EntryTimeframe, 0);
   if(curM5Bar != lastDiagBar)
   {
      lastDiagBar = curM5Bar;
      Log(StringFormat("SIGNAL CHECK | M15=%s (50:%.1f 200:%.1f) | ADX=%.1f +DI=%.1f -DI=%.1f RSI=%.1f | M5Pull=%s Rej=%s",
          s.bullishM15 ? "BULL" : (s.bearishM15 ? "BEAR" : "FLAT"),
          ema50_M15, ema200_M15, adx, plusDI, minusDI, rsi,
          (bullPullback || bearPullback) ? "YES" : "NO",
          (bullRejection || bearRejection) ? "YES" : "NO"));
   }

   return s;
}

//====================================================================
//  SECTION 7 ─ SPREAD / SLIPPAGE FILTER
//====================================================================

bool SpreadOK()
{
   double ask    = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid    = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double spread = (ask - bid) / _Point;
   gCurrentSpread = spread;

   if(spread > (double)MaxSpreadPoints)
   {
      Log(StringFormat("Spread too high: %.0f pts (max %d)", spread, MaxSpreadPoints));
      return false;
   }
   return true;
}

//====================================================================
//  SECTION 8 ─ RISK MANAGEMENT ENGINE (v1.3)
//====================================================================

bool DailyLossBreached()
{
   if(gDayStartBalance <= 0) return false;
   double limit   = gDayStartBalance * (DailyLossLimitPct / 100.0);
   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double floatPL = equity - balance;
   double dayPL   = gDailyRealizedPL + floatPL;

   if(dayPL <= -limit)
   {
      Log(StringFormat("Daily loss limit breached: dayPL=%.2f limit=-%.2f (ref DayStartBal=%.2f)",
                       dayPL, limit, gDayStartBalance));
      return true;
   }
   return false;
}

bool DailyDrawdownBreached()
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(equity > gDayPeakEquity) gDayPeakEquity = equity;
   if(gDayPeakEquity <= 0) return false;

   double ddPct = (gDayPeakEquity - equity) / gDayPeakEquity * 100.0;
   if(ddPct >= DailyDrawdownPct)
   {
      Log(StringFormat("Daily drawdown breached: %.2f%% >= %.2f%% (equity=%.2f, DayPeakEq=%.2f)",
                       ddPct, DailyDrawdownPct, equity, gDayPeakEquity));
      return true;
   }
   return false;
}

bool AccountDrawdownBreached()
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(equity > gAccountPeakEquity) gAccountPeakEquity = equity;
   if(gAccountPeakEquity <= 0) return false;

   double ddPct = (gAccountPeakEquity - equity) / gAccountPeakEquity * 100.0;
   if(ddPct > gMaxDrawdownObserved)
      gMaxDrawdownObserved = ddPct;

   if(ddPct >= MaxDrawdownPct)
   {
      Log(StringFormat("Max account drawdown breached: %.2f%% >= %.2f%% (equity=%.2f, AcctPeakEq=%.2f)",
                       ddPct, MaxDrawdownPct, equity, gAccountPeakEquity));
      return true;
   }
   return false;
}

bool FreeMarginOK(double lots, ENUM_ORDER_TYPE orderType)
{
   double price = (orderType == ORDER_TYPE_BUY)
                  ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                  : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double marginNeeded = 0;
   if(!OrderCalcMargin(orderType, _Symbol, lots, price, marginNeeded))
   {
      Log(StringFormat("OrderCalcMargin failed (err %d).", GetLastError()));
      return false;
   }
   double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double minFree    = equity * (MinFreeMarginPct / 100.0);

   if(freeMargin - marginNeeded < minFree)
   {
      Log(StringFormat("Insufficient free margin: have=%.2f need=%.2f minFree=%.2f",
                       freeMargin, marginNeeded, minFree));
      return false;
   }
   return true;
}

double CalculateExistingBasketRiskUSD(bool logErrors = true)
{
   double totalRisk = 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!PosInfo.SelectByIndex(i)) continue;
      if(PosInfo.Symbol() != _Symbol || PosInfo.Magic() != (ulong)MagicNumber) continue;

      double sl = PosInfo.StopLoss();
      if(sl <= 0.0)
      {
         if(logErrors)
            Log(StringFormat("Existing position #%I64u has no SL — blocking additional basket risk.", PosInfo.Ticket()));
         return -1.0;
      }

      ENUM_ORDER_TYPE oType = (PosInfo.PositionType() == POSITION_TYPE_BUY)
                              ? ORDER_TYPE_BUY
                              : ORDER_TYPE_SELL;
      double slProfit = 0.0;
      if(!OrderCalcProfit(oType, _Symbol, PosInfo.Volume(), PosInfo.PriceOpen(), sl, slProfit))
      {
         if(logErrors)
            Log(StringFormat("OrderCalcProfit failed for existing position #%I64u (err %d).",
                             PosInfo.Ticket(), GetLastError()));
         return -1.0;
      }

      // If SL is already moved to Break-Even or profit, remaining SL risk is 0
      if(slProfit < 0.0)
         totalRisk += MathAbs(slProfit);
   }
   return totalRisk;
}

double GetEffectiveRiskPct()
{
   if(gConsecutiveLosses <= 0 || PostSL_RiskFactor >= 1.0)
      return RiskPerBasketPct;
   int cappedLosses = MathMin(gConsecutiveLosses, 2);
   return RiskPerBasketPct * MathPow(PostSL_RiskFactor, cappedLosses);
}

double GetRemainingBasketRiskUSD(bool logErrors = true)
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double effPct = GetEffectiveRiskPct();
   double totalBudget = equity * (effPct / 100.0);
   double existingRisk = CalculateExistingBasketRiskUSD(logErrors);
   if(existingRisk < 0.0) return 0.0;
   return MathMax(0.0, totalBudget - existingRisk);
}

double CalcLot(double atr, ENUM_ORDER_TYPE orderType, bool logErrors = true)
{
   if(UseFixedLot)
      return NormLot(FixedLot);

   double slDist  = atr * ATR_SL_Multiplier;
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(slDist <= 0.0 || minLot <= 0.0 || lotStep <= 0.0)
   {
      if(logErrors)
         Log("CalcLot rejected: invalid symbol volume or SL distance.");
      return 0.0;
   }

   double remainingRiskUSD = GetRemainingBasketRiskUSD(logErrors);
   if(remainingRiskUSD <= 0.0)
   {
      if(logErrors)
         Log("CalcLot rejected: remaining basket risk budget is $0.00.");
      return 0.0;
   }

   double price = (orderType == ORDER_TYPE_BUY)
                  ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                  : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double slPrice = (orderType == ORDER_TYPE_BUY)
                  ? NormalizeDouble(price - slDist, _Digits)
                  : NormalizeDouble(price + slDist, _Digits);

   double profitAtMinLot = 0.0;
   if(!OrderCalcProfit(orderType, _Symbol, minLot, price, slPrice, profitAtMinLot))
   {
      if(logErrors)
         Log(StringFormat("CalcLot rejected: OrderCalcProfit failed for minLot %.2f (err %d).",
                          minLot, GetLastError()));
      return 0.0;
   }
   if(profitAtMinLot >= 0.0)
   {
      if(logErrors)
         Log("CalcLot rejected: OrderCalcProfit returned non-negative profit at SL.");
      return 0.0;
   }

   double minLotLossUSD = MathAbs(profitAtMinLot);
   if(minLotLossUSD > remainingRiskUSD + 1e-6)
   {
      if(logErrors)
         Log(StringFormat("RISK REJECTION: min lot %.2f SL loss ($%.4f) exceeds remaining basket risk budget ($%.4f).",
                          minLot, minLotLossUSD, remainingRiskUSD));
      return 0.0;
   }

   double profitAt1Lot = 0.0;
   if(!OrderCalcProfit(orderType, _Symbol, 1.0, price, slPrice, profitAt1Lot) || profitAt1Lot >= 0.0)
   {
      if(logErrors)
         Log(StringFormat("CalcLot rejected: OrderCalcProfit failed for 1.0 lot (err %d).", GetLastError()));
      return 0.0;
   }

   double lossPer1Lot = MathAbs(profitAt1Lot);
   double rawLots     = remainingRiskUSD / lossPer1Lot;

   double lots = MathFloor(rawLots / lotStep) * lotStep;
   lots = MathMin(lots, maxLot);
   lots = NormalizeDouble(lots, LotDecimals());

   if(lots < minLot - 1e-9)
   {
      if(logErrors)
         Log(StringFormat("RISK REJECTION: floored lot %.4f < broker minimum %.4f.", lots, minLot));
      return 0.0;
   }

   double actualProfitAtSL = 0.0;
   if(!OrderCalcProfit(orderType, _Symbol, lots, price, slPrice, actualProfitAtSL) || actualProfitAtSL >= 0.0)
   {
      if(logErrors)
         Log("CalcLot rejected: final OrderCalcProfit verification failed.");
      return 0.0;
   }
   if(MathAbs(actualProfitAtSL) > remainingRiskUSD + 1e-6)
   {
      if(logErrors)
         Log(StringFormat("RISK REJECTION: final lot %.2f SL loss ($%.4f) exceeds remaining budget ($%.4f).",
                          lots, MathAbs(actualProfitAtSL), remainingRiskUSD));
      return 0.0;
   }

   double margin = 0.0;
   if(!OrderCalcMargin(orderType, _Symbol, lots, price, margin))
   {
      if(logErrors)
         Log(StringFormat("CalcLot rejected: OrderCalcMargin failed (err %d).", GetLastError()));
      return 0.0;
   }

   return lots;
}

bool ValidateBrokerSpecs(double lots, double slPoints)
{
   long stopLevel = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(stopLevel > 0 && (long)slPoints < stopLevel)
   {
      Log(StringFormat("SL distance %.0f pts < broker stop level %d pts. Rejecting.",
                       slPoints, (int)stopLevel));
      return false;
   }

   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(lots < minLot - 1e-9)
   {
      Log(StringFormat("Lot %.4f < broker minimum %.4f. Rejecting.", lots, minLot));
      return false;
   }

   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(lots > maxLot + 1e-9)
   {
      Log(StringFormat("Lot %.4f > broker maximum %.4f. Rejecting.", lots, maxLot));
      return false;
   }

   return true;
}

//====================================================================
//  SECTION 9 ─ BASKET MANAGEMENT & RELIABLE CLOSURE
//====================================================================

int CountBasketPositions(ENUM_POSITION_TYPE pType)
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(PosInfo.SelectByIndex(i))
      {
         bool symMatch   = (PosInfo.Symbol() == _Symbol);
         bool magicMatch = CloseAllSymbolPositions ? true : (PosInfo.Magic() == (ulong)MagicNumber);
         if(symMatch && magicMatch && PosInfo.PositionType() == pType)
            count++;
      }
   }
   return count;
}

int CountAllBasketPositions()
{
   return CountBasketPositions(POSITION_TYPE_BUY)
        + CountBasketPositions(POSITION_TYPE_SELL);
}

double BasketFloatPL()
{
   double pl = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PosInfo.SelectByIndex(i))
      {
         bool symMatch   = (PosInfo.Symbol() == _Symbol);
         bool magicMatch = CloseAllSymbolPositions ? true : (PosInfo.Magic() == (ulong)MagicNumber);
         if(symMatch && magicMatch)
            pl += PosInfo.Profit() + PosInfo.Swap() + PosInfo.Commission();
      }
   return pl;
}

double BasketLowestBuyPrice()
{
   double lowest = DBL_MAX;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PosInfo.SelectByIndex(i))
         if(PosInfo.Symbol() == _Symbol && PosInfo.Magic() == (ulong)MagicNumber &&
            PosInfo.PositionType() == POSITION_TYPE_BUY)
            if(PosInfo.PriceOpen() < lowest) lowest = PosInfo.PriceOpen();
   return (lowest == DBL_MAX) ? 0.0 : lowest;
}

double BasketHighestSellPrice()
{
   double highest = -DBL_MAX;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PosInfo.SelectByIndex(i))
         if(PosInfo.Symbol() == _Symbol && PosInfo.Magic() == (ulong)MagicNumber &&
            PosInfo.PositionType() == POSITION_TYPE_SELL)
            if(PosInfo.PriceOpen() > highest) highest = PosInfo.PriceOpen();
   return (highest == -DBL_MAX) ? 0.0 : highest;
}

bool ClosePositionReliable(ulong ticket)
{
   int maxRetries = MathMax(1, CloseRetryCount);

   for(int attempt = 1; attempt <= maxRetries; attempt++)
   {
      if(!PosInfo.SelectByTicket(ticket))
      {
         Log(StringFormat("Ticket #%I64u already closed.", ticket));
         return true;
      }

      bool res = Trade.PositionClose(ticket, MaxSlippage);
      int  rc  = (int)Trade.ResultRetcode();

      if(res && rc == TRADE_RETCODE_DONE)
      {
         if(!PosInfo.SelectByTicket(ticket))
         {
            Log(StringFormat("CLOSE CONFIRMED ticket #%I64u (attempt %d/%d, retcode=%d).",
                             ticket, attempt, maxRetries, rc));
            return true;
         }
         Log(StringFormat("CLOSE UNVERIFIED ticket #%I64u still present after DONE (attempt %d/%d).",
                          ticket, attempt, maxRetries));
      }
      else
      {
         Log(StringFormat("CLOSE FAILED ticket #%I64u (attempt %d/%d): code=%d (%s)",
                          ticket, attempt, maxRetries, rc, Trade.ResultRetcodeDescription()));
      }

      if(attempt < maxRetries && !MQLInfoInteger(MQL_TESTER))
         Sleep(CloseRetryDelayMs);
   }

   Log(StringFormat("CRITICAL: Failed to confirm close of ticket #%I64u after %d attempts.",
                    ticket, maxRetries));
   return false;
}

void CloseAllPositions(string reason)
{
   Log(StringFormat("CloseAllPositions called: %s (CloseAllSymbol=%s)", reason, CloseAllSymbolPositions?"YES":"NO"));

   ulong tickets[];
   int   total = PositionsTotal();
   for(int i = 0; i < total; i++)
   {
      if(PosInfo.SelectByIndex(i))
      {
         bool symMatch   = (PosInfo.Symbol() == _Symbol);
         bool magicMatch = CloseAllSymbolPositions ? true : (PosInfo.Magic() == (ulong)MagicNumber);
         if(symMatch && magicMatch)
         {
            int sz = ArraySize(tickets);
            ArrayResize(tickets, sz + 1);
            tickets[sz] = PosInfo.Ticket();
         }
      }
   }

   int failed = 0;
   for(int k = 0; k < ArraySize(tickets); k++)
   {
      if(!ClosePositionReliable(tickets[k]))
         failed++;
   }

   if(failed > 0)
      Log(StringFormat("WARNING: %d position(s) could not be confirmed closed during '%s'.", failed, reason));

   SaveDailyState();
}

//====================================================================
//  SECTION 10 ─ BASKET TP / SL & PROFIT LOCK (BE + TRAILING)
//====================================================================

void CheckBasketTPSL()
{
   if(CountAllBasketPositions() == 0) return;

   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
   double floatPL = BasketFloatPL();

   double tpTarget = 0.0;
   double slFloor  = 0.0;

   if(EnableBurstMode)
   {
      // 1:2 RR target — only active if BurstStopAtTargetRR=true (default=false now)
      if(BurstStopAtTargetRR && gBurstTargetPrice > 0.0 && gLastBurstDir != 0)
      {
         double curPrice = (gLastBurstDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID)
                                               : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         bool targetHit  = (gLastBurstDir > 0) ? (curPrice >= gBurstTargetPrice)
                                               : (curPrice <= gBurstTargetPrice);
         if(targetHit)
         {
            Log(StringFormat("1:2 RR TARGET REACHED (price=%.2f, target=%.2f) — closing & stopping chain.", curPrice, gBurstTargetPrice));
            gBurstPendingDir  = 0;
            gBurstTargetPrice = 0.0;
            gBurstWinStreak   = 0;
            CloseAllPositions("1:2 RR Target TP");
            return;
         }
      }

      if(BurstUsePctTP)
      {
         tpTarget = equity * (BurstTP_Pct / 100.0);
         slFloor  = equity * (BurstSL_Pct / 100.0);
      }
      else
      {
         // Scale TP with lot size so bigger lots still close quickly
         int    stepMult = MathMin(gBurstWinStreak, BurstMaxWinSteps);
         double scale    = (BurstWinLotMultiplier > 1.0 && stepMult > 0) ? MathPow(BurstWinLotMultiplier, stepMult) : 1.0;
         tpTarget = BurstTP_USD * scale;
         slFloor  = BurstSL_USD;
      }
   }
   else
   {
      tpTarget = UsePctBasketTPSL ? (equity * (BasketTP_Pct / 100.0)) : BasketTP_USD;
      slFloor  = UsePctBasketTPSL ? (equity * (BasketSL_Pct / 100.0)) : BasketSL_USD;
   }

   // Always log basket state so user can see in Journal why close fires or not
   static datetime lastBasketLog = 0;
   datetime nowt = TimeCurrent();
   if(nowt - lastBasketLog >= 10)
   {
      Log(StringFormat("BASKET STATE | pos=%d floatPL=%.2f tpTarget=%.2f slFloor=%.2f streak=%d",
          CountAllBasketPositions(), floatPL, tpTarget, slFloor, gBurstWinStreak));
      lastBasketLog = nowt;
   }

   if(tpTarget > 0 && floatPL >= tpTarget)
   {
      int closedDir = gLastBurstDir;
      Log(StringFormat(">>> BASKET TP HIT: floatPL=%.2f >= target=%.2f — CLOSING ALL", floatPL, tpTarget));
      CloseAllPositions("Basket TP");
      if(EnableBurstMode && BurstInstantReentry && closedDir != 0 && CountAllBasketPositions() == 0)
      {
         Log(StringFormat(">>> INSTANT RE-ENTRY PENDING: dir=%s", closedDir>0?"BUY":"SELL"));
         gBurstPendingDir = closedDir;
      }
      return;
   }
   if(slFloor < 0 && floatPL <= slFloor)
   {
      Log(StringFormat(">>> BASKET SL HIT: floatPL=%.2f <= slFloor=%.2f — CLOSING ALL", floatPL, slFloor));
      gBurstPendingDir = 0;
      CloseAllPositions("Basket SL");
   }
}

double CalcBurstLot()
{
   double baseLot;
   if(BurstAutoScaleLot)
   {
      double equity = AccountInfoDouble(ACCOUNT_EQUITY);
      baseLot = NormLot(MathMax(BurstLotPerOrder, (equity / 100.0) * BurstScalePer100USD));
   }
   else
      baseLot = NormLot(BurstLotPerOrder);

   // Progressive scaling: apply win-streak multiplier
   if(BurstWinLotMultiplier > 1.0 && gBurstWinStreak > 0)
   {
      int steps = MathMin(gBurstWinStreak, BurstMaxWinSteps);
      double scaled = baseLot * MathPow(BurstWinLotMultiplier, steps);
      return NormLot(scaled);
   }
   return baseLot;
}

bool OpenBurstOrders(bool buySig, double atr)
{
   if(!SpreadOK()) return false;

   int countToOpen = MathMin(MathMax(BurstOrderCount, 1), 10);
   double lot = CalcBurstLot();
   ENUM_ORDER_TYPE oType = buySig ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;

   int opened = 0;
   for(int i = 0; i < countToOpen; i++)
   {
      if(!FreeMarginOK(lot, oType))
      {
         Log(StringFormat("Burst stopped at %d/%d orders: insufficient free margin.", opened, countToOpen));
         break;
      }

      double price = buySig ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double sl = 0.0;
      double tp = 0.0;

      if(BurstSL_ATR > 0 && atr > 0)
         sl = buySig ? NormalizeDouble(price - atr * BurstSL_ATR, _Digits)
                     : NormalizeDouble(price + atr * BurstSL_ATR, _Digits);
      if(BurstTP_ATR > 0 && atr > 0)
         tp = buySig ? NormalizeDouble(price + atr * BurstTP_ATR, _Digits)
                     : NormalizeDouble(price - atr * BurstTP_ATR, _Digits);

      bool ok = buySig ? OpenBuy(lot, sl, tp) : OpenSell(lot, sl, tp);
      if(!ok) break;
      opened++;
   }

   if(opened > 0)
   {
      gBurstCycleCounted = false;
      gLastBurstDir      = buySig ? 1 : -1;
      Log(StringFormat("BURST OPENED: %d/%d %s orders @ %.2f lots each (streak=%d).",
                       opened, countToOpen, buySig ? "BUY" : "SELL", lot, gBurstWinStreak));
      return true;
   }
   return false;
}

void RunBurstEngine(MarketSignal &sig)
{
   if(!EnableBurstMode || !sig.valid) return;
   if(CountAllBasketPositions() > 0)  return; // wait for current burst to close

   datetime curBar = iTime(_Symbol, EntryTimeframe, 0);

   bool buySig  = (sig.bullishM5 && sig.bullishM15);
   bool sellSig = (sig.bearishM5 && sig.bearishM15);

   if(!buySig && !sellSig) return;
   if(buySig && gLastBuyBarTime == curBar)   return;
   if(sellSig && gLastSellBarTime == curBar) return;

   if(OpenBurstOrders(buySig, sig.atr))
   {
      double entryPrice = buySig ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      gBurstTargetPrice = buySig ? NormalizeDouble(entryPrice + sig.atr * ATR_TP_Multiplier, _Digits)
                                 : NormalizeDouble(entryPrice - sig.atr * ATR_TP_Multiplier, _Digits);
      gBurstStopPrice   = buySig ? NormalizeDouble(entryPrice - sig.atr * ATR_SL_Multiplier, _Digits)
                                 : NormalizeDouble(entryPrice + sig.atr * ATR_SL_Multiplier, _Digits);
      Log(StringFormat("BURST 1:2 RR ZONE SET: Entry=%.2f SL=%.2f TargetTP=%.2f",
                       entryPrice, gBurstStopPrice, gBurstTargetPrice));
      if(buySig)  gLastBuyBarTime  = curBar;
      if(sellSig) gLastSellBarTime = curBar;
   }
}

void ManageOpenPositions()
{
   if(!EnableBreakEven && !EnableTrailing) return;
   if(CountAllBasketPositions() == 0) return;

   double atr = GetBuffer(hATR_M5, 1);
   if(atr == EMPTY_VALUE || atr <= 0.0) return;

   long stopLevelPts = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minStopDist = (double)stopLevelPts * _Point;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(!PosInfo.SelectByIndex(i)) continue;
      if(PosInfo.Symbol() != _Symbol || PosInfo.Magic() != (ulong)MagicNumber) continue;

      ulong  ticket = PosInfo.Ticket();
      double openPx = PosInfo.PriceOpen();
      double curSL  = PosInfo.StopLoss();
      double curTP  = PosInfo.TakeProfit();
      double newSL  = curSL;

      if(PosInfo.PositionType() == POSITION_TYPE_BUY)
      {
         double profitDist = bid - openPx;

         if(EnableBreakEven && profitDist >= atr * BE_TriggerATR)
         {
            double beSL = NormalizeDouble(openPx + atr * BE_LockATR, _Digits);
            if(beSL > newSL && bid - beSL >= minStopDist)
               newSL = beSL;
         }

         if(EnableTrailing && profitDist >= atr * TrailStartATR)
         {
            double trailSL = NormalizeDouble(bid - atr * TrailDistATR, _Digits);
            if(trailSL > newSL && bid - trailSL >= minStopDist)
               newSL = trailSL;
         }

         if(newSL > curSL + _Point)
         {
            if(!Trade.PositionModify(ticket, newSL, curTP))
               Log(StringFormat("Modify BUY #%I64u failed: %d", ticket, Trade.ResultRetcode()));
         }
      }
      else if(PosInfo.PositionType() == POSITION_TYPE_SELL)
      {
         double profitDist = openPx - ask;

         if(EnableBreakEven && profitDist >= atr * BE_TriggerATR)
         {
            double beSL = NormalizeDouble(openPx - atr * BE_LockATR, _Digits);
            if((newSL == 0.0 || beSL < newSL) && beSL - ask >= minStopDist)
               newSL = beSL;
         }

         if(EnableTrailing && profitDist >= atr * TrailStartATR)
         {
            double trailSL = NormalizeDouble(ask + atr * TrailDistATR, _Digits);
            if((newSL == 0.0 || trailSL < newSL) && trailSL - ask >= minStopDist)
               newSL = trailSL;
         }

         if(newSL > 0.0 && (curSL == 0.0 || newSL < curSL - _Point))
         {
            if(!Trade.PositionModify(ticket, newSL, curTP))
               Log(StringFormat("Modify SELL #%I64u failed: %d", ticket, Trade.ResultRetcode()));
         }
      }
   }
}

//====================================================================
//  SECTION 11 ─ EMERGENCY EQUITY PROTECTION
//====================================================================

void CheckEquityProtection()
{
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);

   if(equity > gDayPeakEquity)     gDayPeakEquity     = equity;
   if(equity > gAccountPeakEquity) gAccountPeakEquity = equity;

   if(gAccountPeakEquity > 0)
   {
      double dd = (gAccountPeakEquity - equity) / gAccountPeakEquity * 100.0;
      if(dd > gMaxDrawdownObserved)
         gMaxDrawdownObserved = dd;
   }

   if(balance <= 0) return;

   double floor = balance * (EquityStopPct / 100.0);
   if(equity < floor && CountAllBasketPositions() > 0)
   {
      Log(StringFormat("EMERGENCY EQUITY PROTECTION TRIGGERED: equity=%.2f < floor=%.2f (%.1f%% of bal=%.2f)",
                       equity, floor, EquityStopPct, balance));
      gEmergencyStop = true;
      SaveDailyState();
      CloseAllPositions("Equity Protection");
   }
}

//====================================================================
//  SECTION 12 ─ TRADE EXECUTION MANAGER
//====================================================================

ENUM_ORDER_TYPE_FILLING GetFillingMode()
{
   long fillFlags = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fillFlags & SYMBOL_FILLING_FOK) != 0) return ORDER_FILLING_FOK;
   if((fillFlags & SYMBOL_FILLING_IOC) != 0) return ORDER_FILLING_IOC;
   return ORDER_FILLING_RETURN;
}

bool OpenBuy(double lots, double sl, double tp)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   Trade.SetDeviationInPoints(MaxSlippage);
   Trade.SetTypeFilling(GetFillingMode());

   string comment = StringFormat("%s_B_%d", EA_Comment, MagicNumber);
   bool   res     = Trade.Buy(lots, _Symbol, ask, sl, tp, comment);
   int    rc      = (int)Trade.ResultRetcode();

   if(!res || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
   {
      Log(StringFormat("BUY FAILED code=%d: %s | lots=%.2f ask=%.5f sl=%.5f tp=%.5f",
                       rc, Trade.ResultRetcodeDescription(), lots, ask, sl, tp));
      return false;
   }
   Log(StringFormat("BUY OK lots=%.2f ask=%.5f sl=%.5f tp=%.5f", lots, ask, sl, tp));
   return true;
}

bool OpenSell(double lots, double sl, double tp)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   Trade.SetDeviationInPoints(MaxSlippage);
   Trade.SetTypeFilling(GetFillingMode());

   string comment = StringFormat("%s_S_%d", EA_Comment, MagicNumber);
   bool   res     = Trade.Sell(lots, _Symbol, bid, sl, tp, comment);
   int    rc      = (int)Trade.ResultRetcode();

   if(!res || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
   {
      Log(StringFormat("SELL FAILED code=%d: %s | lots=%.2f bid=%.5f sl=%.5f tp=%.5f",
                       rc, Trade.ResultRetcodeDescription(), lots, bid, sl, tp));
      return false;
   }
   Log(StringFormat("SELL OK lots=%.2f bid=%.5f sl=%.5f tp=%.5f", lots, bid, sl, tp));
   return true;
}

//====================================================================
//  SECTION 13 ─ SCALPING ENGINE (Initial Entry & Trend Continuation)
//====================================================================

void RunScalpingEngine(MarketSignal &sig)
{
   if(!sig.valid) return;

   datetime curBar = iTime(_Symbol, EntryTimeframe, 0);

   //── BUY signal ─────────────────────────────────────────────────────
   if(sig.bullishM5 && sig.bullishM15)
   {
      if(gLastBuyBarTime != curBar)
      {
         int totalOpen    = CountAllBasketPositions();
         int existingBuys = CountBasketPositions(POSITION_TYPE_BUY);

         if(totalOpen < MaxGridPositions && existingBuys < MaxPositionsPerDirection && existingBuys < 1)
         {
            if(SpreadOK())
            {
               double lots = CalcLot(sig.atr, ORDER_TYPE_BUY);
               if(lots > 0.0)
               {
                  double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
                  double sl    = NormalizeDouble(ask - sig.atr * ATR_SL_Multiplier, _Digits);
                  double tp    = NormalizeDouble(ask + sig.atr * ATR_TP_Multiplier, _Digits);
                  double slPts = (ask - sl) / _Point;

                  if(ValidateBrokerSpecs(lots, slPts) && FreeMarginOK(lots, ORDER_TYPE_BUY))
                  {
                     if(OpenBuy(lots, sl, tp))
                        gLastBuyBarTime = curBar;
                  }
               }
            }
         }
      }
   }

   //── SELL signal ────────────────────────────────────────────────────
   if(sig.bearishM5 && sig.bearishM15)
   {
      if(gLastSellBarTime != curBar)
      {
         int totalOpen     = CountAllBasketPositions();
         int existingSells = CountBasketPositions(POSITION_TYPE_SELL);

         if(totalOpen < MaxGridPositions && existingSells < MaxPositionsPerDirection && existingSells < 1)
         {
            if(SpreadOK())
            {
               double lots = CalcLot(sig.atr, ORDER_TYPE_SELL);
               if(lots > 0.0)
               {
                  double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
                  double sl    = NormalizeDouble(bid + sig.atr * ATR_SL_Multiplier, _Digits);
                  double tp    = NormalizeDouble(bid - sig.atr * ATR_TP_Multiplier, _Digits);
                  double slPts = (sl - bid) / _Point;

                  if(ValidateBrokerSpecs(lots, slPts) && FreeMarginOK(lots, ORDER_TYPE_SELL))
                  {
                     if(OpenSell(lots, sl, tp))
                        gLastSellBarTime = curBar;
                  }
               }
            }
         }
      }
   }
}

//====================================================================
//  SECTION 14 ─ GRID ENGINE (Global Cap, Basket Risk, No Martingale)
//====================================================================

void RunBuyGrid(MarketSignal &sig, datetime curBar)
{
   int totalOpen = CountAllBasketPositions();
   if(totalOpen >= MaxGridPositions) return;

   int buyCount = CountBasketPositions(POSITION_TYPE_BUY);
   if(buyCount <= 0 || buyCount >= MaxPositionsPerDirection) return;
   if(!sig.bullishM15 || gLastGridBuyBarTime == curBar) return;

   double atr       = sig.atr;
   double lowestBuy = BasketLowestBuyPrice();
   double ask       = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double gridGap   = atr * GridATR_Multiplier;

   if(lowestBuy <= 0 || ask >= lowestBuy - gridGap) return;
   if(!SpreadOK()) return;

   double baseLot = CalcLot(atr, ORDER_TYPE_BUY);
   if(baseLot <= 0.0) return;

   double mult    = MathMin(GridLotMultiplier, 1.0);
   double gridLot = UseFixedGridLot
                    ? baseLot
                    : NormalizeDouble(MathFloor((baseLot * MathPow(mult, buyCount)) / SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP)) * SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), LotDecimals());

   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(gridLot < minLot - 1e-9)
   {
      Log(StringFormat("Grid BUY rejected: lot %.4f < minLot %.4f.", gridLot, minLot));
      return;
   }

   if(!FreeMarginOK(gridLot, ORDER_TYPE_BUY)) return;

   double sl   = NormalizeDouble(ask - atr * ATR_SL_Multiplier, _Digits);
   double tp   = NormalizeDouble(ask + atr * ATR_TP_Multiplier, _Digits);
   double slPts= (ask - sl) / _Point;

   if(!ValidateBrokerSpecs(gridLot, slPts)) return;

   if(OpenBuy(gridLot, sl, tp))
      gLastGridBuyBarTime = curBar;
}

void RunSellGrid(MarketSignal &sig, datetime curBar)
{
   int totalOpen = CountAllBasketPositions();
   if(totalOpen >= MaxGridPositions) return;

   int sellCount = CountBasketPositions(POSITION_TYPE_SELL);
   if(sellCount <= 0 || sellCount >= MaxPositionsPerDirection) return;
   if(!sig.bearishM15 || gLastGridSellBarTime == curBar) return;

   double atr         = sig.atr;
   double highestSell = BasketHighestSellPrice();
   double bid         = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double gridGap     = atr * GridATR_Multiplier;

   if(highestSell <= 0 || bid <= highestSell + gridGap) return;
   if(!SpreadOK()) return;

   double baseLot = CalcLot(atr, ORDER_TYPE_SELL);
   if(baseLot <= 0.0) return;

   double mult    = MathMin(GridLotMultiplier, 1.0);
   double gridLot = UseFixedGridLot
                    ? baseLot
                    : NormalizeDouble(MathFloor((baseLot * MathPow(mult, sellCount)) / SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP)) * SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), LotDecimals());

   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(gridLot < minLot - 1e-9)
   {
      Log(StringFormat("Grid SELL rejected: lot %.4f < minLot %.4f.", gridLot, minLot));
      return;
   }

   if(!FreeMarginOK(gridLot, ORDER_TYPE_SELL)) return;

   double sl   = NormalizeDouble(bid + atr * ATR_SL_Multiplier, _Digits);
   double tp   = NormalizeDouble(bid - atr * ATR_TP_Multiplier, _Digits);
   double slPts= (sl - bid) / _Point;

   if(!ValidateBrokerSpecs(gridLot, slPts)) return;

   if(OpenSell(gridLot, sl, tp))
      gLastGridSellBarTime = curBar;
}

void RunGridEngine(MarketSignal &sig)
{
   if(!EnableGrid || !sig.valid) return;
   datetime curBar = iTime(_Symbol, EntryTimeframe, 0);
   RunBuyGrid(sig, curBar);
   RunSellGrid(sig, curBar);
}

//====================================================================
//  SECTION 15 ─ PROFESSIONAL DASHBOARD
//====================================================================

void DashRow(int x, int y, int pad, int lh, int &row,
             string label, string value, color valClr)
{
   string lName = DASH_PFX + "L" + IntegerToString(row);
   string vName = DASH_PFX + "V" + IntegerToString(row);

   if(ObjectFind(0, lName) < 0)
      ObjectCreate(0, lName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, lName, OBJPROP_CORNER,    CORNER_LEFT_UPPER);
   ObjectSetInteger(0, lName, OBJPROP_XDISTANCE, x + pad);
   ObjectSetInteger(0, lName, OBJPROP_YDISTANCE, y + pad + row * lh);
   ObjectSetInteger(0, lName, OBJPROP_COLOR,     DashFG);
   ObjectSetInteger(0, lName, OBJPROP_FONTSIZE,  7);
   ObjectSetString (0, lName, OBJPROP_FONT,      "Consolas");
   ObjectSetString (0, lName, OBJPROP_TEXT,      label);
   ObjectSetInteger(0, lName, OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0, lName, OBJPROP_HIDDEN,    true);

   if(ObjectFind(0, vName) < 0)
      ObjectCreate(0, vName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, vName, OBJPROP_CORNER,    CORNER_LEFT_UPPER);
   ObjectSetInteger(0, vName, OBJPROP_XDISTANCE, x + 130);
   ObjectSetInteger(0, vName, OBJPROP_YDISTANCE, y + pad + row * lh);
   ObjectSetInteger(0, vName, OBJPROP_COLOR,     valClr);
   ObjectSetInteger(0, vName, OBJPROP_FONTSIZE,  7);
   ObjectSetString (0, vName, OBJPROP_FONT,      "Consolas");
   ObjectSetString (0, vName, OBJPROP_TEXT,      value);
   ObjectSetInteger(0, vName, OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0, vName, OBJPROP_HIDDEN,    true);

   row++;
}

void CreateRect(string name, int x, int y, int w, int h, color bg)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER,     CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE,  x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE,  y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE,      w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE,      h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR,    bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0, name, OBJPROP_COLOR,      C'40,40,60');
   ObjectSetInteger(0, name, OBJPROP_BACK,       false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN,     true);
}

void CreateButton(string name, int x, int y, int w, int h,
                  string text, color fg, color bg)
{
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER,     CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE,  x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE,  y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE,      w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE,      h);
   ObjectSetString (0, name, OBJPROP_TEXT,       text);
   ObjectSetInteger(0, name, OBJPROP_COLOR,      fg);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR,    bg);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE,   8);
   ObjectSetString (0, name, OBJPROP_FONT,       "Consolas");
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_BACK,       false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN,     false);
}

void UpdateDashboard()
{
   if(!ShowDashboard) return;

   int x   = DashX;
   int y   = DashY;
   int w   = 240;
   int lh  = 16;
   int pad = 6;

   double balance  = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity   = AccountInfoDouble(ACCOUNT_EQUITY);
   double floatPL  = equity - balance;
   double dayPL    = gDailyRealizedPL + floatPL;
   int    openPos  = CountAllBasketPositions();
   double atrVal   = GetBuffer(hATR_M5, 1);
   double curLot   = (atrVal != EMPTY_VALUE && atrVal > 0)
                     ? CalcLot(atrVal, ORDER_TYPE_BUY, false) : 0;
   double riskExp  = (equity > 0)
                     ? MathMax(0.0, CalculateExistingBasketRiskUSD(false)) / equity * 100.0 : 0;
   double pf       = (gGrossLoss > 0) ? gGrossProfit / gGrossLoss : 0;

   bool inCooldown   = (gCooldownUntilTime > TimeCurrent());
   bool riskBreached = DailyLossBreached() || DailyDrawdownBreached() || AccountDrawdownBreached();
   string status  = gEmergencyStop ? "EMERGENCY STOP"
                    : riskBreached  ? "RISK LIMIT"
                    : inCooldown    ? "SL COOLDOWN"
                    : "ACTIVE";
   color statusClr = gEmergencyStop ? DashLoss
                     : (riskBreached || inCooldown) ? DashWarning
                     : DashProfit;

   string sep = "--------------------------------";

   int totalRows = 15;
   CreateRect(DASH_PFX + "BG", x, y, w, totalRows * lh + pad * 2 + 28, DashBG);

   string tName = DASH_PFX + "Title";
   if(ObjectFind(0, tName) < 0) ObjectCreate(0, tName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, tName, OBJPROP_CORNER,    CORNER_LEFT_UPPER);
   ObjectSetInteger(0, tName, OBJPROP_XDISTANCE, x + pad);
   ObjectSetInteger(0, tName, OBJPROP_YDISTANCE, y + pad);
   ObjectSetInteger(0, tName, OBJPROP_COLOR,     DashFG);
   ObjectSetInteger(0, tName, OBJPROP_FONTSIZE,  8);
   ObjectSetString (0, tName, OBJPROP_FONT,      "Consolas");
   ObjectSetString (0, tName, OBJPROP_TEXT,      "HUDI GOLD SCALPER v1.4");
   ObjectSetInteger(0, tName, OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0, tName, OBJPROP_HIDDEN,    true);

   string sName = DASH_PFX + "Sep";
   if(ObjectFind(0, sName) < 0) ObjectCreate(0, sName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, sName, OBJPROP_CORNER,    CORNER_LEFT_UPPER);
   ObjectSetInteger(0, sName, OBJPROP_XDISTANCE, x + pad);
   ObjectSetInteger(0, sName, OBJPROP_YDISTANCE, y + pad + lh);
   ObjectSetInteger(0, sName, OBJPROP_COLOR,     DashFG);
   ObjectSetInteger(0, sName, OBJPROP_FONTSIZE,  7);
   ObjectSetString (0, sName, OBJPROP_FONT,      "Consolas");
   ObjectSetString (0, sName, OBJPROP_TEXT,      sep);
   ObjectSetInteger(0, sName, OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0, sName, OBJPROP_HIDDEN,    true);

   int row = 2;
   DashRow(x,y,pad,lh,row, "STATUS :", status,                                                 statusClr);
   DashRow(x,y,pad,lh,row, "BALANCE:", StringFormat("$ %.2f", balance),                        DashFG);
   DashRow(x,y,pad,lh,row, "EQUITY :", StringFormat("$ %.2f", equity),                         DashFG);
   DashRow(x,y,pad,lh,row, "FLOAT  :", StringFormat("$ %.2f", floatPL),  floatPL  >= 0 ? DashProfit : DashLoss);
   DashRow(x,y,pad,lh,row, "DAY P/L:", StringFormat("$ %.2f", dayPL),    dayPL    >= 0 ? DashProfit : DashLoss);
   DashRow(x,y,pad,lh,row, "POSITNS:", StringFormat("%d / %d", openPos, MaxGridPositions),     DashFG);
   DashRow(x,y,pad,lh,row, "LOT SZ :", curLot > 0 ? StringFormat("%.2f", curLot) : "REJECTED", curLot > 0 ? DashFG : DashWarning);
   DashRow(x,y,pad,lh,row, "SPREAD :", StringFormat("%.0f pts", gCurrentSpread),
                            gCurrentSpread > (double)MaxSpreadPoints ? DashLoss : DashProfit);
   DashRow(x,y,pad,lh,row, "GRID   :", EnableGrid ? "ON" : "OFF",        EnableGrid ? DashWarning : DashFG);
   DashRow(x,y,pad,lh,row, "MAX DD :", StringFormat("%.2f%%", gMaxDrawdownObserved),
                            gMaxDrawdownObserved > MaxDrawdownPct ? DashLoss : DashFG);
   DashRow(x,y,pad,lh,row, "RISK % :", StringFormat("%.2f%%", riskExp),
                            riskExp > RiskPerBasketPct ? DashLoss : DashFG);
   DashRow(x,y,pad,lh,row, "W / L  :", StringFormat("%d / %d", gWinTrades, gLossTrades),      DashFG);
   DashRow(x,y,pad,lh,row, "PF     :", pf > 0 ? StringFormat("%.2f", pf) : "N/A",             DashFG);

   string btnTxt = gEmergencyStop ? "[ RESUME TRADING ]" : "[ EMERGENCY STOP ]";
   color  btnBG  = gEmergencyStop ? clrDarkGreen : clrFireBrick;
   CreateButton(BTN_ESTOP, x + pad, y + pad + row * lh + 4, w - pad * 2, 20,
                btnTxt, clrWhite, btnBG);

   ChartRedraw(0);
}

void RemoveDashboard()
{
   ObjectsDeleteAll(0, DASH_PFX);
   ObjectDelete(0, BTN_ESTOP);
   ChartRedraw(0);
}

//====================================================================
//  SECTION 16 ─ PERFORMANCE STATISTICS & DEAL ACCOUNTING
//====================================================================

bool IsDealProcessed(ulong dealTicket)
{
   int n = ArraySize(gProcessedDeals);
   for(int i = n - 1; i >= 0; i--)
      if(gProcessedDeals[i] == dealTicket)
         return true;
   return false;
}

void MarkDealProcessed(ulong dealTicket)
{
   int n = ArraySize(gProcessedDeals);
   if(n >= 512)
   {
      int keep = 256;
      for(int i = 0; i < keep; i++)
         gProcessedDeals[i] = gProcessedDeals[n - keep + i];
      ArrayResize(gProcessedDeals, keep + 1);
      gProcessedDeals[keep] = dealTicket;
   }
   else
   {
      ArrayResize(gProcessedDeals, n + 1);
      gProcessedDeals[n] = dealTicket;
   }
}

void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest     &request,
                        const MqlTradeResult      &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;

   ulong dealTicket = trans.deal;
   if(dealTicket == 0 || IsDealProcessed(dealTicket)) return;

   if(!HistoryDealSelect(dealTicket)) return;

   string dealSym   = HistoryDealGetString(dealTicket, DEAL_SYMBOL);
   long   dealMagic = HistoryDealGetInteger(dealTicket, DEAL_MAGIC);
   long   dealEntry = HistoryDealGetInteger(dealTicket, DEAL_ENTRY);

   if(dealSym != _Symbol || dealMagic != (long)MagicNumber) return;
   if(dealEntry != DEAL_ENTRY_OUT && dealEntry != DEAL_ENTRY_INOUT && dealEntry != DEAL_ENTRY_OUT_BY) return;

   MarkDealProcessed(dealTicket);

   double profit     = HistoryDealGetDouble(dealTicket, DEAL_PROFIT);
   double commission = HistoryDealGetDouble(dealTicket, DEAL_COMMISSION);
   double swap       = HistoryDealGetDouble(dealTicket, DEAL_SWAP);
   double fee        = HistoryDealGetDouble(dealTicket, DEAL_FEE);
   double netPL      = profit + commission + swap + fee;
   datetime dealTime = (datetime)HistoryDealGetInteger(dealTicket, DEAL_TIME);

   gTotalTrades++;
   if(netPL > 0.0)
   {
      gWinTrades++;
      gGrossProfit += netPL;
      gConsecutiveLosses = 0;
      gLastTPCloseTime   = TimeCurrent();

      // Burst progressive lot: advance win streak once per burst cycle
      if(EnableBurstMode && BurstWinLotMultiplier > 1.0 && !gBurstCycleCounted)
      {
         gBurstCycleCounted = true;
         gBurstWinStreak++;
         if(gBurstWinStreak > BurstMaxWinSteps) gBurstWinStreak = BurstMaxWinSteps; // cap
         Log(StringFormat("BURST WIN CYCLE: streak=%d, next lot=%.3f x %.1f^%d",
                          gBurstWinStreak, BurstLotPerOrder, BurstWinLotMultiplier, MathMin(gBurstWinStreak, BurstMaxWinSteps)));
      }

      // Trend-continuation: allow fresh re-entry on next eligible check after cooldown
      if(EnableTrendContinuation)
      {
         gLastBuyBarTime  = 0;
         gLastSellBarTime = 0;
         gLastEntryBar    = 0;
      }
   }
   else
   {
      gLossTrades++;
      gGrossLoss += MathAbs(netPL);
      gConsecutiveLosses++;

      // Burst progressive lot: reset on loss
      if(EnableBurstMode)
      {
         gBurstPendingDir = 0;
         if(gBurstWinStreak > 0)
         {
            Log(StringFormat("BURST LOSS: resetting win streak (%d→0), lot back to base %.3f",
                             gBurstWinStreak, BurstLotPerOrder));
            gBurstWinStreak = 0;
         }
      }

      if(CooldownBarsAfterSL > 0)
      {
         gCooldownUntilTime = TimeCurrent() + CooldownBarsAfterSL * PeriodSeconds(EntryTimeframe);
         Log(StringFormat("Post-SL Cooldown active for %d bars; consecutive losses=%d; next risk=%.2f%%",
                          CooldownBarsAfterSL, gConsecutiveLosses, GetEffectiveRiskPct()));
      }
   }

   if(IsSameDay(dealTime, gLastDayDate))
      gDailyRealizedPL += netPL;

   SaveDailyState();
   Log(StringFormat("Deal #%I64u accounted: netPL=%.2f (prof=%.2f comm=%.2f swap=%.2f fee=%.2f) DayPL=%.2f",
                    dealTicket, netPL, profit, commission, swap, fee, gDailyRealizedPL));
}

void PrintStats()
{
   double pf      = (gGrossLoss > 0) ? gGrossProfit / gGrossLoss : 0.0;
   double winRate = (gTotalTrades > 0)
                    ? (double)gWinTrades / gTotalTrades * 100.0 : 0.0;

   Print("============================================");
   Print("   HUDI GOLD SCALPER v1.3 -- SESSION STATS ");
   Print("============================================");
   PrintFormat("  Total Trades  : %d",               gTotalTrades);
   PrintFormat("  Win / Loss    : %d / %d (%.1f%%)", gWinTrades, gLossTrades, winRate);
   PrintFormat("  Gross Profit  : $%.2f",            gGrossProfit);
   PrintFormat("  Gross Loss    : $%.2f",            gGrossLoss);
   PrintFormat("  Profit Factor : %.2f",             pf);
   PrintFormat("  Max Drawdown  : %.2f%%",           gMaxDrawdownObserved);
   PrintFormat("  Daily P/L     : $%.2f",            gDailyRealizedPL);
   Print("============================================");
}

//====================================================================
//  SECTION 17 ─ LIVE ACCOUNT GUARD
//====================================================================

bool LiveAccountGuard()
{
   if(AccountInfoInteger(ACCOUNT_TRADE_MODE) != ACCOUNT_TRADE_MODE_DEMO &&
      !EnableLiveTrading)
   {
      static bool warned = false;
      if(!warned)
      {
         Print("[HudiGS] LIVE ACCOUNT DETECTED. EnableLiveTrading=false. EA DISABLED.");
         warned = true;
      }
      return false;
   }
   return true;
}

//====================================================================
//  SECTION 18 ─ ACCOUNT MODE VALIDATION
//====================================================================

bool ValidateAccountMode()
{
   long mode = AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   if(mode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      Log("Account mode: HEDGING (fully supported).");
   else if(mode == ACCOUNT_MARGIN_MODE_RETAIL_NETTING)
      Log("Account mode: NETTING — grid may not open multiple positions; test carefully.");
   else
      Log("Account mode: EXCHANGE.");
   return true;
}

//====================================================================
//  SECTION 19 ─ ONCHART EVENT (Emergency Button)
//====================================================================

void OnChartEvent(const int id, const long &lparam,
                  const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_OBJECT_CLICK && sparam == BTN_ESTOP)
   {
      gEmergencyStop = !gEmergencyStop;

      if(gEmergencyStop)
      {
         Log("EMERGENCY STOP activated by user click.");
         SaveDailyState();
         CloseAllPositions("User Emergency Stop");
      }
      else
      {
         Log("Trading RESUMED by user click.");
         SaveDailyState();
      }

      ObjectSetInteger(0, BTN_ESTOP, OBJPROP_STATE, false);
      UpdateDashboard();
   }
}

//====================================================================
//  SECTION 20 ─ ON INIT
//====================================================================

int OnInit()
{
   Print("============================================");
   Print("   HUDI GOLD SCALPER EA v1.3 -- STARTING   ");
   Print("============================================");

   if(StringFind(_Symbol, "XAU") < 0 && StringFind(_Symbol, "GOLD") < 0)
      PrintFormat("[HudiGS] WARNING: EA designed for XAUUSD/GOLD. Current: %s", _Symbol);

   ValidateAccountMode();

   if(!InitIndicators()) return INIT_FAILED;

   if(ATR_SL_Multiplier <= 0 || ATR_TP_Multiplier <= 0)
   {
      Print("[HudiGS] CRITICAL: ATR_SL_Multiplier and ATR_TP_Multiplier must be > 0.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(EMA_Fast >= EMA_Slow)
   {
      Print("[HudiGS] CRITICAL: EMA_Fast must be less than EMA_Slow.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(GridLotMultiplier > 1.0 || GridLotMultiplier <= 0.0)
   {
      PrintFormat("[HudiGS] CRITICAL: GridLotMultiplier=%.2f invalid. Must be > 0 and <= 1.0 (no martingale).", GridLotMultiplier);
      return INIT_PARAMETERS_INCORRECT;
   }
   if(MaxGridPositions < 1 || MaxPositionsPerDirection < 1)
   {
      Print("[HudiGS] CRITICAL: MaxGridPositions and MaxPositionsPerDirection must be >= 1.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(RiskPerBasketPct <= 0 || DailyLossLimitPct <= 0 || DailyDrawdownPct <= 0 || MaxDrawdownPct <= 0)
   {
      Print("[HudiGS] CRITICAL: Risk and drawdown percentage limits must be > 0.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(PostSL_RiskFactor <= 0 || PostSL_RiskFactor > 1.0)
   {
      Print("[HudiGS] CRITICAL: PostSL_RiskFactor must be > 0 and <= 1.0.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(EnableBurstMode)
   {
      if(BurstOrderCount < 1 || BurstOrderCount > 10)
      {
         Print("[HudiGS] CRITICAL: BurstOrderCount must be between 1 and 10.");
         return INIT_PARAMETERS_INCORRECT;
      }
      Print("[HudiGS] WARNING: EnableBurstMode=true (HIGH RISK). Use on Demo or small dedicated accounts only!");
   }

   Trade.SetExpertMagicNumber(MagicNumber);
   Trade.SetDeviationInPoints(MaxSlippage);

   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   gAccountPeakEquity = eq;
   gDayPeakEquity     = eq;

   LoadDailyState();
   CheckNewDay();

   // Wait for current candle to finish before evaluating first entry (prevents instant blind trades on attach/load)
   gLastEntryBar = iTime(_Symbol, EntryTimeframe, 0);

   if(ShowDashboard) UpdateDashboard();

   Log("EA initialised successfully. Version 1.3 (Trend-Riding + BE/Trailing + % Basket).");
   return INIT_SUCCEEDED;
}

//====================================================================
//  SECTION 21 ─ ON DEINIT
//====================================================================

void OnDeinit(const int reason)
{
   PrintStats();
   SaveDailyState();
   ReleaseIndicators();
   RemoveDashboard();
   PrintFormat("[HudiGS] EA removed. DeInit reason code: %d", reason);
}

//====================================================================
//  SECTION 22 ─ ON TICK (Main Loop)
//====================================================================

void OnTick()
{
   // 1. Live account guard
   if(!LiveAccountGuard()) return;

   // 2. Emergency stop lockout (remains active until explicit user reset)
   if(gEmergencyStop) { UpdateDashboard(); return; }

   // 3. Daily day-reset check
   CheckNewDay();

   // 4. Emergency equity protection (every tick)
   CheckEquityProtection();
   if(gEmergencyStop) { UpdateDashboard(); return; }

   // 5. Manage Break-Even & Trailing Stop (every tick)
   ManageOpenPositions();

   // 6. Basket TP/SL (every tick)
   CheckBasketTPSL();

   // 7. Update live spread sample
   gCurrentSpread = (SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                   - SymbolInfoDouble(_Symbol, SYMBOL_BID)) / _Point;

   // 8. Dashboard refresh
   UpdateDashboard();

   // 9. Post-SL cooldown & post-TP anti-churn cooldown
   datetime now = TimeCurrent();
   if(gCooldownUntilTime > now) return;
   if(gLastTPCloseTime > 0 && (now - gLastTPCloseTime) < ReentryCooldownSec) return;

   // 10. Bar gate: entry/grid logic only on new bar open (bypassed when instant burst re-entry is pending)
   datetime barTime = iTime(_Symbol, EntryTimeframe, 0);
   if(gBurstPendingDir == 0)
   {
      if(barTime == gLastEntryBar) return;
      gLastEntryBar = barTime;
   }

   // 11. Separate Drawdown & Daily Loss gates
   if(DailyLossBreached())
   {
      Log("Daily loss limit active — no new entries.");
      return;
   }
   if(DailyDrawdownBreached())
   {
      Log("Daily drawdown limit active — no new entries.");
      return;
   }
   if(AccountDrawdownBreached())
   {
      Log("Max account drawdown limit active — no new entries.");
      return;
   }

   // 11b. Instant Burst Re-Entry (no re-analysis needed after profitable basket close, stops near 1:2 RR Target)
   if(EnableBurstMode && BurstInstantReentry && gBurstPendingDir != 0 && CountAllBasketPositions() == 0)
   {
      double atr = GetBuffer(hATR_M5, 1);
      if(atr > 0)
      {
         bool isBuy = (gBurstPendingDir > 0);
         gBurstPendingDir = 0;

         // Ensure we still have at least 0.5 ATR room left to Target TP
         if(BurstStopAtTargetRR && gBurstTargetPrice > 0.0)
         {
            double curPrice = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
            double distLeft = isBuy ? (gBurstTargetPrice - curPrice) : (curPrice - gBurstTargetPrice);
            if(distLeft < atr * 0.5)
            {
               Log(StringFormat("BURST CHAIN STOPPED: price %.2f is within 0.5 ATR of Target TP %.2f.", curPrice, gBurstTargetPrice));
               gBurstTargetPrice = 0.0;
               gBurstWinStreak   = 0;
               return;
            }
         }

         Log(StringFormat("BURST INSTANT RE-ENTRY: %s without re-analysis (streak=%d).",
                          isBuy ? "BUY" : "SELL", gBurstWinStreak));
         if(OpenBurstOrders(isBuy, atr))
         {
            if(isBuy) gLastBuyBarTime  = barTime;
            else      gLastSellBarTime = barTime;
         }
         return;
      }
   }

   // 12. Market analysis (uses confirmed closed candle values)
   MarketSignal sig = AnalyseMarket();
   if(!sig.valid) return;

   // 13. Execution engine: Burst Mode (if opted-in) OR Standard Scalping + Controlled Grid
   if(EnableBurstMode)
   {
      RunBurstEngine(sig);
   }
   else
   {
      RunScalpingEngine(sig);
      RunGridEngine(sig);
   }
}

//====================================================================
//  END OF FILE  ─  HudiGoldScalper.mq5  v1.4
//====================================================================
