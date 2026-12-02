//+------------------------------------------------------------------+
//| Dashboard.mqh - on-chart panels: EA status + prop compliance      |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_DASHBOARD_MQH__
#define __HUDI_V3_DASHBOARD_MQH__

#include "Types.mqh"
#include "Logger.mqh"
#include "MarketAnalyzer.mqh"
#include "MarketStructure.mqh"
#include "SignalEngine.mqh"
#include "LotProgression.mqh"
#include "PropFirmManager.mqh"
#include "RiskManager.mqh"
#include "BasketExecutor.mqh"
#include "BasketManager.mqh"
#include "TradeStateManager.mqh"

#define HV3_PREFIX "HV3_"

class CDashboard
{
private:
   //--- module pointers
   CPropFirmManager   *m_prop;
   CRiskManager       *m_risk;
   CBasketManager     *m_basket;
   CBasketExecutor    *m_ex;
   CSignalEngine      *m_engine;
   CMarketAnalyzer    *m_an;
   CMarketStructure   *m_ms;
   CLotProgression    *m_lot;
   CTradeStateManager *m_tsm;

   //--- external status
   string m_actionText;
   string m_errorText;
   bool   m_autoTrading;
   bool   m_paused;
   int    m_basketOrderCount;
   double m_basketTP;
   double m_basketSL;

   //--- button requests (consumed by main EA)
   bool   m_reqToggleAuto;
   bool   m_reqTogglePause;
   bool   m_reqEmergencyClose;
   bool   m_reqResetBreach;

   //--- layout
   int m_leftX, m_leftY, m_rightX, m_rightY;
   int m_leftW, m_rightW;

   //+---------------------------------------------------------------+
   //| Create or update a text label                                 |
   //+---------------------------------------------------------------+
   void Lbl(const string key, const string text, const int x, const int y,
            const color clr, const int fontSize = 9)
   {
      string name = HV3_PREFIX + key;
      if(ObjectFind(0, name) < 0)
      {
         ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
         ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
         ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      }
      ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
      ObjectSetString(0, name, OBJPROP_TEXT, text);
   }

   //+---------------------------------------------------------------+
   //| Create a background panel                                      |
   //+---------------------------------------------------------------+
   void Bg(const string key, const int x, const int y, const int w, const int h)
   {
      string name = HV3_PREFIX + key;
      if(ObjectFind(0, name) < 0)
      {
         ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
         ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
         ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
         ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
         ObjectSetInteger(0, name, OBJPROP_BGCOLOR, C'20,24,32');
         ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
         ObjectSetInteger(0, name, OBJPROP_COLOR, clrDimGray);
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      }
   }

   //+---------------------------------------------------------------+
   //| Create a button                                                |
   //+---------------------------------------------------------------+
   void Btn(const string key, const string text, const int x, const int y,
            const int w, const int h, const color bg)
   {
      string name = HV3_PREFIX + key;
      if(ObjectFind(0, name) < 0)
      {
         ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
         ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
         ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
         ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
         ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
         ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
         ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
         ObjectSetString(0, name, OBJPROP_FONT, "Arial");
         ObjectSetInteger(0, name, OBJPROP_STATE, false);
      }
      ObjectSetString(0, name, OBJPROP_TEXT, text);
   }

public:
   CDashboard()
   {
      m_prop = NULL; m_risk = NULL; m_basket = NULL; m_ex = NULL;
      m_engine = NULL; m_an = NULL; m_ms = NULL; m_lot = NULL; m_tsm = NULL;
      m_actionText = "-";
      m_errorText = "-";
      m_autoTrading = true;
      m_paused = false;
      m_basketOrderCount = 10;
      m_basketTP = 10.0;
      m_basketSL = -25.0;
      m_reqToggleAuto = false;
      m_reqTogglePause = false;
      m_reqEmergencyClose = false;
      m_reqResetBreach = false;
      m_leftX = 8;   m_leftY = 18;  m_leftW = 250;
      m_rightX = 268; m_rightY = 18; m_rightW = 270;
   }

   void Init(CPropFirmManager *prop, CRiskManager *risk, CBasketManager *basket,
             CBasketExecutor *ex, CSignalEngine *engine, CMarketAnalyzer *an,
             CMarketStructure *ms, CLotProgression *lot, CTradeStateManager *tsm,
             const int basketOrderCount, const double basketTP, const double basketSL)
   {
      m_prop = prop; m_risk = risk; m_basket = basket; m_ex = ex;
      m_engine = engine; m_an = an; m_ms = ms; m_lot = lot; m_tsm = tsm;
      m_basketOrderCount = basketOrderCount;
      m_basketTP = basketTP;
      m_basketSL = basketSL;
   }

   //+---------------------------------------------------------------+
   //| External status setters                                        |
   //+---------------------------------------------------------------+
   void SetAction(const string a) { m_actionText = a; }
   void SetError(const string e)  { m_errorText = (e == "" ? "-" : e); }
   void SetAutoTrading(const bool on) { m_autoTrading = on; }
   void SetPaused(const bool p) { m_paused = p; }

   //+---------------------------------------------------------------+
   //| Button request accessors (main consumes and resets)            |
   //+---------------------------------------------------------------+
   bool ConsumeToggleAuto()        { bool v = m_reqToggleAuto;        m_reqToggleAuto = false;        return v; }
   bool ConsumeTogglePause()       { bool v = m_reqTogglePause;       m_reqTogglePause = false;       return v; }
   bool ConsumeEmergencyClose()   { bool v = m_reqEmergencyClose;    m_reqEmergencyClose = false;    return v; }
   bool ConsumeResetBreach()      { bool v = m_reqResetBreach;       m_reqResetBreach = false;       return v; }

   //+---------------------------------------------------------------+
   //| Build panels and buttons                                      |
   //+---------------------------------------------------------------+
   void Create()
   {
      Bg("BGL", m_leftX, m_leftY, m_leftW, 335);
      Bg("BGR", m_rightX, m_rightY, m_rightW, 235);
      int bx = m_leftX + 4;
      int by = m_leftY + 340;
      Btn("BTN_AUTO", "DISABLE AUTO", bx,        by, 118, 24, clrFireBrick);
      Btn("BTN_PAUSE", "PAUSE",       bx + 122,  by, 118, 24, clrDarkOrange);
      Btn("BTN_EMERG", "EMERGENCY CLOSE", bx,    by + 28, 118, 24, clrCrimson);
      Btn("BTN_RESET", "RESET BREACH", bx + 122, by + 28, 118, 24, clrDarkSlateGray);
      HudiLogInfo("Dashboard created");
   }

   void Destroy()
   {
      ObjectsDeleteAll(0, HV3_PREFIX);
      ChartRedraw();
   }

   //+---------------------------------------------------------------+
   //| Redraw all values                                              |
   //+---------------------------------------------------------------+
   void Update()
   {
      if(m_prop == NULL || m_tsm == NULL || m_an == NULL)
         return;

      double bal = AccountInfoDouble(ACCOUNT_BALANCE);
      double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
      double fm  = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      double dayPL = bal + (m_basket != NULL ? m_basket.FloatingPL() : 0.0) - m_prop.DayStartBalance();
      double dayDDpct = (m_prop.DayStartBalance() > 0.0 && dayPL < 0.0)
                        ? -dayPL / m_prop.DayStartBalance() * 100.0 : 0.0;
      double spread = m_an.SpreadPoints();
      double rsi = m_an.RSI(0);
      double adx = m_an.ADX(0);
      int openCnt = (m_basket != NULL ? m_basket.OpenCount() : 0);
      double bpl = (m_basket != NULL ? m_basket.FloatingPL() : 0.0);
      double tlots = (m_basket != NULL ? m_basket.TotalLots() : 0.0);
      double lotPer = (m_basket != NULL && m_basket.LotPerTrade() > 0.0)
                      ? m_basket.LotPerTrade()
                      : (m_lot != NULL ? m_lot.LotPerTrade(m_basketOrderCount) : 0.0);

      string stateTxt = m_tsm.StateText();
      if(m_tsm.State() == STATE_COOLDOWN)
         stateTxt = stateTxt + " " + IntegerToString(m_tsm.CooldownSecondsLeft()) + "s";
      if(m_tsm.State() == STATE_EMERGENCY_STOP)
         stateTxt = "EMERGENCY STOP";

      color stClr = clrWhite;
      if(m_tsm.State() == STATE_EMERGENCY_STOP) stClr = clrRed;
      else if(m_basket != NULL && m_basket.IsActive()) stClr = clrGold;

      //================= LEFT PANEL =================
      int x = m_leftX + 8;
      int y = m_leftY + 6;
      int line = 14;
      Lbl("T0", "HUDI GOLD SCALPER v3.0", x, y, clrGold, 11); y += line + 4;
      Lbl("T1", "STATE: " + stateTxt, x, y, stClr); y += line;
      Lbl("T2", StringFormat("BAL: %.2f  EQ: %.2f", bal, eq), x, y, clrWhite); y += line;
      Lbl("T3", StringFormat("FLOAT P/L: %+.2f", bpl), x, y, bpl >= 0 ? clrLime : clrTomato); y += line;
      Lbl("T4", "STRUCTURE: " + (m_ms != NULL ? m_ms.Label() : "-"), x, y, clrSilver); y += line;
      int sigDir = (m_engine != NULL ? m_engine.Direction() : 0);
      string sigTxt = (sigDir > 0 ? "BUY" : (sigDir < 0 ? "SELL" : "NONE"));
      color sigClr = (sigDir > 0 ? clrLime : (sigDir < 0 ? clrTomato : clrSilver));
      Lbl("T5", "SIGNAL: " + sigTxt + "  SCORE: " +
          DoubleToString(m_engine != NULL ? m_engine.Score() : 0.0, 0) +
          " (" + (m_engine != NULL ? m_engine.ModeText() : "-") + ")", x, y, sigClr); y += line;
      Lbl("T6", "REASON: " + (m_engine != NULL ? m_engine.Reason() : "-"), x, y, clrSilver); y += line;
      Lbl("T7", StringFormat("BASKET #%d  CYCLE %d", m_basket != NULL ? m_basket.Id() : 0,
          m_lot != NULL ? m_lot.Cycle() : 1), x, y, clrWhite); y += line;
      Lbl("T8", StringFormat("POSITIONS: %d/%d", openCnt, m_basketOrderCount), x, y, clrWhite); y += line;
      Lbl("T9", StringFormat("LOT/POS: %.2f  TOTAL LOTS: %.2f", lotPer, tlots), x, y, clrWhite); y += line;
      Lbl("T10", StringFormat("BASKET P/L: %+.2f", bpl), x, y, bpl >= 0 ? clrLime : clrTomato); y += line;
      Lbl("T11", StringFormat("BASKET TP: %.2f  SL: %.2f", m_basketTP, m_basketSL), x, y, clrSilver); y += line;
      Lbl("T12", StringFormat("DAY P/L: %+.2f  DAY DD: %.2f%%", dayPL, dayDDpct), x, y,
          dayPL >= 0 ? clrLime : clrTomato); y += line;
      Lbl("T13", StringFormat("SPREAD: %.0f  ADX: %.1f  RSI: %.1f", spread, adx, rsi), x, y, clrSilver); y += line;
      string riskTxt = (m_risk != NULL ? m_risk.StatusText() : "-");
      color riskClr = (riskTxt == "OK") ? clrLime : clrOrange;
      Lbl("T14", "RISK: " + riskTxt, x, y, riskClr); y += line;
      Lbl("T15", StringFormat("WIN RATE: %.1f%%  W/L/T: %d/%d/%d",
          m_tsm.WinRate(), m_tsm.Wins(), m_tsm.Losses(), m_tsm.TotalBaskets()),
          x, y, clrWhite); y += line;
      Lbl("T16", StringFormat("FREE MARGIN: %.2f (%.1f%%)", fm,
          (eq > 0 ? fm / eq * 100.0 : 0.0)), x, y, clrSilver); y += line;
      Lbl("T17", "CYCLES TODAY: " + IntegerToString(m_tsm.CyclesToday()) +
          "  CONSEC L: " + IntegerToString(m_tsm.ConsecutiveLosses()), x, y, clrSilver); y += line;
      Lbl("T18", "ACTION: " + m_actionText, x, y, clrGold); y += line;
      Lbl("T19", "ERROR: " + m_errorText, x, y, clrTomato); y += line;

      //================= RIGHT PANEL (PROP) =================
      int rx = m_rightX + 8;
      int ry = m_rightY + 6;
      Lbl("P0", "PROP FIRM COMPLIANCE", rx, ry, clrGold, 10); ry += line + 4;
      Lbl("P1", "FIRM: " + m_prop.Firm(), rx, ry, clrWhite); ry += line;
      //--- deposit baseline, clearly labelled
      Lbl("P2", StringFormat("DEPOSIT: $%.2f (baseline)", m_prop.InitialBalance()),
          rx, ry, clrDeepSkyBlue); ry += line;
      Lbl("P3", StringFormat("BAL: %.2f  EQ: %.2f", bal, eq), rx, ry, clrWhite); ry += line;

      string dailyTxt;
      if(m_prop.DailyLossPct() > 0.0)
         dailyTxt = StringFormat("DAILY REM: $%.2f (%.2f%% limit) LV: $%.2f",
                                 m_prop.DailyRemaining(eq), m_prop.DailyLossPct(),
                                 m_prop.DailyBreachLevel());
      else
         dailyTxt = "DAILY REM: DISABLED";
      color dClr = (m_prop.DailyLossPct() > 0.0 && m_prop.DailyBreached()) ? clrRed :
                   (m_prop.DailyLossPct() > 0.0 && m_prop.DailyRemaining(eq) < 50.0 ? clrOrange : clrLime);
      Lbl("P4", dailyTxt, rx, ry, dClr); ry += line;

      string ddTxt;
      color ddClr;
      if(m_prop.MaxDDPct() > 0.0)
      {
         ddTxt = StringFormat("MAX DD: $%.2f rem (%.2f%% limit) NOW: %.2f%%",
                              m_prop.MaxDDRemaining(eq), m_prop.MaxDDPct(),
                              m_prop.CurrentDDPct(eq));
         ddClr = (m_prop.MaxDDRemaining(eq) <= 0.0) ? clrRed :
                 (m_prop.MaxDDRemaining(eq) < m_prop.InitialBalance() * 0.05 ? clrOrange : clrLime);
      }
      else
      {
         ddTxt = "MAX DD: DISABLED";
         ddClr = clrLime;
      }
      Lbl("P5", ddTxt, rx, ry, ddClr); ry += line;
      Lbl("P6", StringFormat("DD BREACH LEVEL: $%.2f", m_prop.DDLevel()), rx, ry, clrDeepSkyBlue); ry += line;

      double prog = m_prop.TargetProgressPct(eq);
      double tgt = m_prop.TargetPct();
      string progTxt = (tgt > 0.0)
                       ? StringFormat("TARGET: %.2f%% / %.2f%% %s", prog, tgt,
                                      (prog >= tgt ? "REACHED" : ""))
                       : StringFormat("TARGET: %.2f%% (no target)", prog);
      Lbl("P7", progTxt, rx, ry, (tgt > 0.0 && prog >= tgt) ? clrLime : clrWhite); ry += line;

      string termTxt;
      color termClr;
      if(m_prop.MaxDDBreached())      { termTxt = "BLOCKED (MAX DD BREACH)"; termClr = clrRed; }
      else if(m_prop.DailyBreached()) { termTxt = "BLOCKED (DAILY BREACH)";  termClr = clrRed; }
      else if(!m_autoTrading)         { termTxt = "BLOCKED (AUTO OFF)";       termClr = clrOrange; }
      else if(m_paused)               { termTxt = "BLOCKED (PAUSED)";        termClr = clrOrange; }
      else                            { termTxt = "ALLOWED";                 termClr = clrLime; }
      Lbl("P8", "TRADE TERM: " + termTxt, rx, ry, termClr); ry += line;

      string ddTypeTxt = "STATIC";
      if(m_prop.DDType() == DD_EQUITY_TRAILING)  ddTypeTxt = "EQUITY TRAILING";
      if(m_prop.DDType() == DD_BALANCE_TRAILING) ddTypeTxt = "BALANCE TRAILING";
      Lbl("P9", "DD TYPE: " + ddTypeTxt +
          StringFormat("  PEAK EQ: %.2f", m_prop.PeakEquity()), rx, ry, clrSilver); ry += line;

      //--- button labels reflect live toggles
      ObjectSetString(0, HV3_PREFIX + "BTN_AUTO", OBJPROP_TEXT,
                      m_autoTrading ? "DISABLE AUTO" : "ENABLE AUTO");
      ObjectSetString(0, HV3_PREFIX + "BTN_PAUSE", OBJPROP_TEXT,
                      m_paused ? "RESUME" : "PAUSE");
      ObjectSetInteger(0, HV3_PREFIX + "BTN_AUTO", OBJPROP_BGCOLOR,
                       m_autoTrading ? clrFireBrick : clrSeaGreen);
      ObjectSetInteger(0, HV3_PREFIX + "BTN_PAUSE", OBJPROP_BGCOLOR,
                       m_paused ? clrSeaGreen : clrDarkOrange);

      ChartRedraw();
   }

   //+---------------------------------------------------------------+
   //| Handle chart events (button clicks)                            |
   //+---------------------------------------------------------------+
   void OnChartEvent(const int id, const long lparam, const double dparam, const string sparam)
   {
      if(id != CHARTEVENT_OBJECT_CLICK)
         return;
      if(StringFind(sparam, HV3_PREFIX + "BTN_") != 0)
         return;

      if(sparam == HV3_PREFIX + "BTN_AUTO")
      {
         m_reqToggleAuto = true;
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      }
      else if(sparam == HV3_PREFIX + "BTN_PAUSE")
      {
         m_reqTogglePause = true;
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      }
      else if(sparam == HV3_PREFIX + "BTN_EMERG")
      {
         m_reqEmergencyClose = true;
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      }
      else if(sparam == HV3_PREFIX + "BTN_RESET")
      {
         m_reqResetBreach = true;
         ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      }
   }
};

#endif // __HUDI_V3_DASHBOARD_MQH__
