//+------------------------------------------------------------------+
//|                                        HudiGoldScalper_v3.mq5    |
//|  10-position basket scalper for XAUUSD M1 with prop firm        |
//|  compliance engine. Drawdown is ALWAYS measured from the user   |
//|  deposit baseline (PropInitialBalance) and never re-seeded      |
//|  from live equity.                                               |
//+------------------------------------------------------------------+
#property copyright "HUDI"
#property link      "https://localhost"
#property version   "3.00"
#property description "10-trade basket scalper with prop-firm drawdown protection"

#include "Include/Types.mqh"
#include "Include/Logger.mqh"
#include "Include/PersistenceManager.mqh"
#include "Include/MarketAnalyzer.mqh"
#include "Include/MarketStructure.mqh"
#include "Include/MarketFilters.mqh"
#include "Include/SignalEngine.mqh"
#include "Include/LotProgression.mqh"
#include "Include/PropFirmManager.mqh"
#include "Include/RiskManager.mqh"
#include "Include/BasketExecutor.mqh"
#include "Include/BasketManager.mqh"
#include "Include/TradeStateManager.mqh"
#include "Include/Dashboard.mqh"

//==================================================================
// INPUTS
//==================================================================
input group "=== General ==="
input long   MagicNumber            = 20263000;
input ENUM_TIMEFRAMES PrimaryTimeframe = PERIOD_M1;
input int    BasketOrderCount        = 10;
input int    CooldownSeconds        = 5;
input int    SlippagePoints          = 30;

input group "=== Signal ==="
input bool   ScalperMode             = true;    // true = scalper, false = intelligent
input bool   UseIntrabarSignal       = true;
input int    EMA_FastPeriod          = 9;
input int    EMA_SlowPeriod          = 21;
input int    RSI_Period              = 14;
input int    ADX_Period              = 14;
input int    ATR_Period              = 14;
input double ScalpRSI_Overbought     = 78.0;
input double ScalpRSI_Oversold       = 22.0;
input double ScalpMinCandleBodyPct   = 15.0;
input double ScalpMinADX             = 0.0;     // 0 = disabled

input group "=== Intelligent mode ==="
input int    MinConfluenceScore      = 3;
input bool   UseMarketStructure      = true;
input bool   UseEMA200Filter         = false;
input bool   UseMACDFilter           = true;
input bool   UseCCIFilter            = false;

input group "=== Lots ==="
input double InitialLot              = 0.01;
input double LotIncrement            = 0.01;
input double MaximumLotPerTrade      = 0.20;
input double MaximumTotalBasketLots  = 2.00;
input int    MaximumCycleNumber      = 10;
input ENUM_PROG_MODE ProgressionMode = PROG_PROFIT_ONLY;
input bool   ResetProgressionAfterLoss = true;

input group "=== Basket exit ==="
input double BasketTP_Money           = 10.0;
input double BasketSL_Money           = -25.0;
input int    MaxHoldingMinutes        = 120;

input group "=== Risk (0 = disabled) ==="
input double MaxDailyLossPct          = 0.0;    // DISABLED by default
input double MaxEquityDrawdownPct     = 10.0;
input int    MaxCyclesPerDay          = 50;
input int    MaxConsecutiveLosses     = 10;
input double MinFreeMarginPct         = 10.0;

input group "=== Prop firm ==="
input double PropInitialBalance       = 0.0;    // 0 = use current balance on FIRST init only
input double PropDailyLossPct         = 0.0;    // DISABLED by default
input double PropMaxDrawdownPct       = 10.0;
input ENUM_DD_TYPE PropDrawdownType   = DD_STATIC;
input string PropFirmName             = "HUDI";
input double PropTargetPct            = 10.0;

input group "=== Filters ==="
input double MaxSpreadPoints          = 350;
input bool   UseSessionFilter         = false;
input int    SessionStartHour         = 0;
input int    SessionEndHour           = 24;

input group "=== Misc ==="
input bool   DebugLogging             = false;

//==================================================================
// GLOBALS
//==================================================================
CMarketAnalyzer    *g_analyzer   = NULL;
CMarketStructure    *g_structure  = NULL;
CMarketFilters      *g_filters    = NULL;
CSignalEngine      *g_engine     = NULL;
CLotProgression    *g_lotProg    = NULL;
CPropFirmManager   *g_prop       = NULL;
CRiskManager       *g_risk       = NULL;
CBasketExecutor    *g_executor   = NULL;
CBasketManager     *g_basket     = NULL;
CTradeStateManager *g_tradeState = NULL;
CDashboard         *g_dashboard  = NULL;
CPersistenceManager g_persist;

bool    g_autoTrading = true;
bool    g_paused = false;
datetime g_lastSaveTime = 0;
datetime g_stateStarted = 0;
int     g_openingRetryCount = 0;
int     g_closingRetryCount = 0;
double  g_savedCycle = 1;

//==================================================================
// Persist current full state
//==================================================================
void SaveCurrentState()
{
   if(g_prop == NULL || g_tradeState == NULL || g_lotProg == NULL)
      return;
   SStateData st;
   ZeroMemory(st);
   st.magic = MagicNumber;
   g_prop.FillState(st);
   g_tradeState.FillState(st);
   st.cycle = g_lotProg.Cycle();
   st.progMode = (int)ProgressionMode;
   g_persist.Save(st);
   g_lastSaveTime = TimeCurrent();
}

//==================================================================
// OnInit
//==================================================================
int OnInit()
{
   LoggerVerbose = DebugLogging;
   string sym = _Symbol;

   HudiLogInfo("=== HUDI GOLD SCALPER v3.0 starting on " + sym + " ===");
   if(StringFind(sym, "XAU") < 0)
      HudiLogWarn("Symbol is not XAUUSD-like: " + sym);

   //--- construct modules
   g_analyzer   = new CMarketAnalyzer();
   g_structure  = new CMarketStructure();
   g_filters    = new CMarketFilters();
   g_engine     = new CSignalEngine();
   g_lotProg    = new CLotProgression();
   g_prop       = new CPropFirmManager();
   g_risk       = new CRiskManager();
   g_executor   = new CBasketExecutor();
   g_basket     = new CBasketManager();
   g_tradeState = new CTradeStateManager();
   g_dashboard  = new CDashboard();

   //--- init analysis chain
   if(!g_analyzer.Init(sym, PrimaryTimeframe, EMA_FastPeriod, EMA_SlowPeriod,
                       RSI_Period, ADX_Period, ATR_Period, 200, 14))
   {
      HudiLogError("Analyzer init failed");
      return INIT_FAILED;
   }
   g_structure.Init(sym, PrimaryTimeframe);
   g_filters.Init(g_analyzer, MaxSpreadPoints, UseSessionFilter,
                  SessionStartHour, SessionEndHour, UseEMA200Filter,
                  UseMACDFilter, UseCCIFilter);
   g_engine.Init(g_analyzer, g_structure, ScalperMode, UseIntrabarSignal,
                 ScalpRSI_Overbought, ScalpRSI_Oversold, ScalpMinCandleBodyPct,
                 ScalpMinADX, MinConfluenceScore, UseMarketStructure);
   g_lotProg.Init(sym, InitialLot, LotIncrement, MaximumLotPerTrade,
                 MaximumTotalBasketLots, MaximumCycleNumber,
                 (int)ProgressionMode, ResetProgressionAfterLoss, 1);
   g_risk.Init(g_prop, MaxDailyLossPct, MaxEquityDrawdownPct,
               MaxCyclesPerDay, MaxConsecutiveLosses, MinFreeMarginPct);
   g_executor.Init(sym, MagicNumber, SlippagePoints);
   g_basket.Init(g_executor, BasketOrderCount, BasketTP_Money,
                 BasketSL_Money, MaxHoldingMinutes);
   g_tradeState.Init();
   g_persist.Init(MagicNumber);

   //--- balance snapshot
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);

   //--- try to restore previous state
   SStateData st;
   ZeroMemory(st);
   bool restored = false;
   if(g_persist.Load(st))
   {
      if(st.magic == MagicNumber)
      {
         g_prop.Restore(st.initialBalance, st.peakEquity, st.peakBalance,
                        st.dayStartBalance, st.lastDay,
                        PropInitialBalance, bal, eq,
                        PropDailyLossPct, PropMaxDrawdownPct, (int)PropDrawdownType,
                        PropFirmName, PropTargetPct);
         g_tradeState.RestoreFromState(st);
         g_lotProg.ForceCycle(st.cycle < 1 ? 1 : st.cycle);
         restored = true;
      }
      else
         HudiLogWarn("Saved state magic mismatch - fresh start");
   }

   if(!restored)
   {
      g_prop.Init(PropInitialBalance, bal, PropDailyLossPct, PropMaxDrawdownPct,
                  (int)PropDrawdownType, PropFirmName, PropTargetPct);
   }

   //--- CRITICAL: peak equity must never be below the deposit baseline
   double baseline = g_prop.InitialBalance();
   HudiLogInfo(StringFormat("Drawdown baseline locked: deposit=%.2f, breachLevel=%.2f (maxDD %.2f%%)",
                           baseline, g_prop.DDLevel(), PropMaxDrawdownPct));

   //--- adopt an open basket after restart
   int openCnt = g_executor.CountByMagic(0);
   if(openCnt > 0)
   {
      int dir = g_executor.BasketDirection();
      datetime ot = g_executor.EarliestOpenTime();
      g_basket.AdoptExisting(g_tradeState.NextBasketId(), dir,
                              g_executor.FirstPositionLots(),
                              ot > 0 ? ot : TimeCurrent());
      g_tradeState.SetState(STATE_MANAGING_BASKET);
      HudiLogInfo(StringFormat("Adopted %d open position(s), dir=%d", openCnt, dir));
   }
   else
   {
      g_tradeState.SetState(STATE_WAIT_FOR_SIGNAL);
   }

   //--- dashboard
   g_dashboard.Init(g_prop, g_risk, g_basket, g_executor, g_engine, g_analyzer,
                    g_structure, g_lotProg, g_tradeState, BasketOrderCount,
                    BasketTP_Money, BasketSL_Money);
   g_dashboard.Create();
   g_dashboard.SetAutoTrading(g_autoTrading);
   g_dashboard.Update();

   EventSetTimer(1);
   SaveCurrentState();
   HudiLogInfo("Init complete");
   return INIT_SUCCEEDED;
}

//==================================================================
// OnDeinit
//==================================================================
void OnDeinit(const int reason)
{
   SaveCurrentState();
   EventKillTimer();
   if(g_dashboard != NULL) { g_dashboard.Destroy(); }

   if(g_analyzer != NULL)   { g_analyzer.Deinit(); delete g_analyzer;   g_analyzer = NULL; }
   if(g_structure != NULL)  { delete g_structure;  g_structure = NULL; }
   if(g_filters != NULL)    { delete g_filters;    g_filters = NULL; }
   if(g_engine != NULL)     { delete g_engine;     g_engine = NULL; }
   if(g_lotProg != NULL)    { delete g_lotProg;    g_lotProg = NULL; }
   if(g_prop != NULL)       { delete g_prop;       g_prop = NULL; }
   if(g_risk != NULL)       { delete g_risk;       g_risk = NULL; }
   if(g_executor != NULL)   { delete g_executor;   g_executor = NULL; }
   if(g_basket != NULL)     { delete g_basket;     g_basket = NULL; }
   if(g_tradeState != NULL) { delete g_tradeState; g_tradeState = NULL; }
   if(g_dashboard != NULL)  { delete g_dashboard;  g_dashboard = NULL; }
   HudiLogInfo("Deinit complete, reason=" + IntegerToString(reason));
}

//==================================================================
// Handle dashboard button requests
//==================================================================
void HandleButtonRequests()
{
   if(g_dashboard == NULL)
      return;
   if(g_dashboard.ConsumeToggleAuto())
   {
      g_autoTrading = !g_autoTrading;
      g_dashboard.SetAutoTrading(g_autoTrading);
      HudiLogInfo("Auto trading " + (g_autoTrading ? "ENABLED" : "DISABLED"));
   }
   if(g_dashboard.ConsumeTogglePause())
   {
      g_paused = !g_paused;
      g_dashboard.SetPaused(g_paused);
      HudiLogInfo(g_paused ? "PAUSED" : "RESUMED");
   }
   if(g_dashboard.ConsumeEmergencyClose())
   {
      HudiLogWarn("EMERGENCY CLOSE requested from dashboard");
      if(g_basket.IsActive() || g_executor.CountByMagic(0) > 0)
      {
         g_executor.CloseAllByMagic();
         g_tradeState.SetState(STATE_CLOSING_BASKET);
      }
   }
   if(g_dashboard.ConsumeResetBreach())
   {
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      double bal = AccountInfoDouble(ACCOUNT_BALANCE);
      g_prop.ResetBreach(eq, bal);
      if(g_tradeState.State() == STATE_EMERGENCY_STOP)
      {
         g_tradeState.SetState(STATE_WAIT_FOR_SIGNAL);
         g_tradeState.StartCooldown(CooldownSeconds);
         g_dashboard.SetAction("BREACH RESET");
      }
   }
}

//==================================================================
// Prop firm guard: returns false when breach (trading must halt)
//==================================================================
bool PropBreachGuard()
{
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   g_prop.OnNewDayIfNeeded(bal);
   g_prop.Update(eq, bal);

   if(!g_prop.IsTradingAllowed())
   {
      string why = g_prop.BlockReason();
      g_dashboard.SetError(why);
      //--- any open basket must be closed immediately
      if(g_executor.CountByMagic(0) > 0)
      {
         g_executor.CloseAllByMagic();
         g_tradeState.SetState(STATE_CLOSING_BASKET);
      }
      else if(g_tradeState.State() != STATE_CLOSING_BASKET &&
              g_tradeState.State() != STATE_VERIFYING_CLOSURE)
      {
         g_tradeState.SetState(STATE_EMERGENCY_STOP);
      }
      return false;
   }
   return true;
}

//==================================================================
// OnTick - the state machine
//==================================================================
void OnTick()
{
   if(g_analyzer == NULL || g_prop == NULL)
      return;

   HandleButtonRequests();

   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double fm  = AccountInfoDouble(ACCOUNT_MARGIN_FREE);

   g_structure.Update();
   g_tradeState.DayRollover();

   //--- prop breach guard first (frozen-baseline drawdown logic)
   if(!PropBreachGuard())
   {
      g_dashboard.SetAction(g_prop.BlockReason());
      g_dashboard.Update();
      return;
   }

   //--- evaluate signal every tick (updated for dashboard too)
   g_engine.Evaluate();

   switch(g_tradeState.State())
   {
      //================================================================
      case STATE_WAIT_FOR_SIGNAL:
      case STATE_CHECK_CONDITIONS:
      case STATE_CHECK_RISK:
      {
         if(!g_autoTrading)
         {
            g_dashboard.SetAction("AUTO DISABLED");
            break;
         }
         if(g_paused)
         {
            g_dashboard.SetAction("PAUSED");
            break;
         }
         if(!g_tradeState.CooldownElapsed())
         {
            g_dashboard.SetAction("COOLDOWN " +
                                  IntegerToString(g_tradeState.CooldownSecondsLeft()) + "s");
            break;
         }

         //--- risk gates (prop manager already passed)
         if(!g_risk.CheckTradingAllowed(eq, bal, fm, g_tradeState.CyclesToday(),
                                        g_tradeState.ConsecutiveLosses()))
         {
            g_dashboard.SetAction("RISK: " + g_risk.BlockReason());
            g_tradeState.SetState(STATE_CHECK_RISK);
            break;
         }

         //--- filters
         int dir = g_engine.Direction();
         if(dir == 0)
         {
            string reason = g_engine.Reason();
            g_dashboard.SetAction("WAIT: " + reason);
            // Log signal rejection every 60 seconds to avoid spam
            static datetime lastLog = 0;
            if(TimeCurrent() - lastLog >= 60)
            {
               HudiLogInfo("SIGNAL BLOCKED: " + reason + 
                          " | Score: " + DoubleToString(g_engine.Score(), 1));
               lastLog = TimeCurrent();
            }
            g_tradeState.SetState(STATE_WAIT_FOR_SIGNAL);
            break;
         }
         double sp = 0;
         if(!g_filters.SpreadOK(sp))
         {
            g_dashboard.SetAction("SPREAD " + DoubleToString(sp, 0));
            g_tradeState.SetState(STATE_CHECK_CONDITIONS);
            break;
         }
         if(!g_filters.SessionOK())
         {
            g_dashboard.SetAction("OUT OF SESSION");
            g_tradeState.SetState(STATE_CHECK_CONDITIONS);
            break;
         }
         if(!g_filters.DirectionalOK(dir))
         {
            g_dashboard.SetAction("FILTER: " + g_filters.BlockedReason(dir));
            g_tradeState.SetState(STATE_CHECK_CONDITIONS);
            break;
         }

         //--- all green: start the basket
         double lotPer = g_lotProg.LotPerTrade(BasketOrderCount);
         if(lotPer <= 0.0)
         {
            g_dashboard.SetError("lot<=0 (check caps)");
            break;
         }
         g_basket.StartBasket(g_tradeState.NextBasketId(), dir, lotPer,
                              TimeCurrent(), eq);
         g_openingRetryCount = 0;
         g_tradeState.SetState(STATE_OPENING_BASKET);
         g_dashboard.SetAction((dir > 0 ? "OPENING BUY BASKET" : "OPENING SELL BASKET"));
         break;
      }

      //================================================================
      case STATE_OPENING_BASKET:
      {
         int missing = g_basket.MissingPositions();
         if(missing <= 0)
         {
            g_tradeState.SetState(STATE_VERIFY_BASKET);
            break;
         }
         int dir = g_basket.Direction();
         double lotPer = g_basket.LotPerTrade();
         if(lotPer <= 0.0)
            lotPer = g_lotProg.LotPerTrade(BasketOrderCount);

         //--- send up to `missing` orders this tick
         int sent = 0;
         for(int i = 0; i < missing; i++)
         {
            if(g_executor.OpenPosition(dir, lotPer,
                  "HudiV3#" + IntegerToString(g_basket.Id())))
               sent++;
            else
            {
               g_dashboard.SetError(g_executor.LastError());
               break;
            }
         }
         g_openingRetryCount++;
         if(g_basket.AllOpened())
            g_tradeState.SetState(STATE_VERIFY_BASKET);
         else if(g_basket.OpenTimedOut())
         {
            HudiLogWarn("Basket open timed out, closing partial basket");
            g_tradeState.SetState(STATE_CLOSING_BASKET);
         }
         else if(g_openingRetryCount > 40)
         {
            HudiLogWarn("Too many opening retries, aborting basket");
            g_tradeState.SetState(STATE_CLOSING_BASKET);
         }
         g_dashboard.SetAction(StringFormat("OPENING %d/%d", g_basket.OpenCount(),
                                            BasketOrderCount));
         break;
      }

      //================================================================
      case STATE_VERIFY_BASKET:
      {
         if(g_basket.OpenCount() >= BasketOrderCount)
         {
            g_closingRetryCount = 0;
            g_tradeState.SetState(STATE_MANAGING_BASKET);
            g_dashboard.SetAction("MANAGING BASKET");
         }
         else if(g_basket.OpenCount() == 0)
         {
            g_tradeState.SetState(STATE_WAIT_FOR_SIGNAL);
            g_tradeState.StartCooldown(CooldownSeconds);
            g_basket.EndBasket();
         }
         else
         {
            //--- partial: keep filling
            g_tradeState.SetState(STATE_OPENING_BASKET);
         }
         break;
      }

      //================================================================
      case STATE_MANAGING_BASKET:
      {
         int exit = g_basket.ExitCheck();
         string why = "";
         if(exit == BASKET_EXIT_TP)   why = "TP HIT";
         if(exit == BASKET_EXIT_SL)   why = "SL HIT";
         if(exit == BASKET_EXIT_TIME) why = "TIME EXIT";
         if(exit != BASKET_EXIT_NONE)
         {
            HudiLogInfo("Basket exit: " + why +
                        StringFormat(" (pl=%.2f)", g_basket.FloatingPL()));
            g_dashboard.SetAction(why);
            g_closingRetryCount = 0;
            g_tradeState.SetState(STATE_CLOSING_BASKET);
         }
         else
         {
            g_dashboard.SetAction(StringFormat("MANAGING %d pos, pl %.2f, %d min",
                                               g_basket.OpenCount(),
                                               g_basket.FloatingPL(),
                                               g_basket.HoldingMinutes()));
         }
         break;
      }

      //================================================================
      case STATE_CLOSING_BASKET:
      {
         if(g_executor.CountByMagic(0) > 0)
         {
            g_executor.CloseAllByMagic();
            g_closingRetryCount++;
            if(g_closingRetryCount > 30)
               g_dashboard.SetError("close stuck: check terminal");
            g_dashboard.SetAction("CLOSING...");
         }
         else
         {
            g_tradeState.SetState(STATE_VERIFYING_CLOSURE);
         }
         break;
      }

      //================================================================
      case STATE_VERIFYING_CLOSURE:
      {
         if(g_executor.CountByMagic(0) == 0)
         {
            g_tradeState.SetState(STATE_UPDATE_CYCLE);
         }
         else
         {
            g_tradeState.SetState(STATE_CLOSING_BASKET);
         }
         break;
      }

      //================================================================
      case STATE_UPDATE_CYCLE:
      {
         datetime from = g_basket.OpenTime();
         if(from == 0)
            from = TimeCurrent() - 86400;
         double realized = g_executor.RealizedPLSince(from);
         g_tradeState.OnBasketClosed(realized);
         g_lotProg.OnBasketResult(realized);
         g_basket.EndBasket();
         g_dashboard.SetAction(StringFormat("CYCLE DONE pl=%.2f", realized));
         g_tradeState.SetState(STATE_COOLDOWN);
         g_tradeState.StartCooldown(CooldownSeconds);
         SaveCurrentState();
         break;
      }

      //================================================================
      case STATE_COOLDOWN:
      {
         if(g_tradeState.CooldownElapsed())
         {
            g_tradeState.SetState(STATE_WAIT_FOR_SIGNAL);
         }
         else
         {
            g_dashboard.SetAction("COOLDOWN " +
                                  IntegerToString(g_tradeState.CooldownSecondsLeft()) + "s");
         }
         break;
      }

      //================================================================
      case STATE_EMERGENCY_STOP:
      {
         g_dashboard.SetAction("EMERGENCY STOP (RESET BREACH to resume)");
         if(g_executor.CountByMagic(0) > 0)
         {
            g_executor.CloseAllByMagic();
            g_tradeState.SetState(STATE_CLOSING_BASKET);
         }
         break;
      }
   }

   g_dashboard.Update();
}

//==================================================================
// OnTimer - dashboard refresh and periodic state save
//==================================================================
void OnTimer()
{
   HandleButtonRequests();

   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   g_prop.OnNewDayIfNeeded(bal);
   g_prop.Update(eq, bal);

   //--- periodic save (every 30s)
   if(TimeCurrent() - g_lastSaveTime >= 30)
      SaveCurrentState();

   g_dashboard.Update();
}

//==================================================================
// OnChartEvent - dashboard buttons
//==================================================================
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(g_dashboard != NULL)
      g_dashboard.OnChartEvent(id, lparam, dparam, sparam);
}
//+------------------------------------------------------------------+
