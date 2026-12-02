//+------------------------------------------------------------------+
//| PropFirmManager.mqh - prop firm compliance engine                 |
//|                                                                   |
//| CRITICAL RULES:                                                   |
//|  - initialBalance = the deposit amount (PropInitialBalance)       |
//|  - initialBalance NEVER changes after first set                  |
//|  - accountPeakEquity is seeded from initialBalance, only goes UP |
//|  - DD breach = equity < initialBalance * (1 - maxDDpct/100)      |
//|  - profit above the baseline is NEVER counted as drawdown         |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_PROPFIRM_MQH__
#define __HUDI_V3_PROPFIRM_MQH__

#include "Types.mqh"
#include "Logger.mqh"

class CPropFirmManager
{
private:
   string m_firm;
   double m_initialBalance;     // deposit baseline - frozen after first init
   double m_peakEquity;        // seeded from initialBalance, only rises
   double m_peakBalance;
   double m_dayStartBalance;   // balance at start of trading day
   double m_dailyLossPct;      // 0 = disabled
   double m_maxDDPct;          // 0 = disabled
   int    m_ddType;            // ENUM_DD_TYPE
   double m_targetPct;         // profit target percent (0 = none)
   int    m_lastDay;
   bool   m_maxDDBreach;
   bool   m_dailyBreach;
   bool   m_seeded;

public:
   CPropFirmManager()
   {
      m_firm = "";
      m_initialBalance = 0.0;
      m_peakEquity = 0.0;
      m_peakBalance = 0.0;
      m_dayStartBalance = 0.0;
      m_dailyLossPct = 0.0;
      m_maxDDPct = 0.0;
      m_ddType = DD_STATIC;
      m_targetPct = 0.0;
      m_lastDay = 0;
      m_maxDDBreach = false;
      m_dailyBreach = false;
      m_seeded = false;
   }

   //+---------------------------------------------------------------+
   //| Fresh initialization (no saved state)                         |
   //+---------------------------------------------------------------+
   void Init(const double propInitialBalance, const double currentBalance,
             const double dailyLossPct, const double maxDDPct, const int ddType,
             const string firm, const double targetPct)
   {
      m_firm = firm;
      m_dailyLossPct = dailyLossPct;
      m_maxDDPct = maxDDPct;
      m_ddType = ddType;
      m_targetPct = targetPct;

      //--- baseline: user deposit amount; 0 means "use current balance
      //--- on FIRST init only". Either way it is frozen afterwards.
      m_initialBalance = (propInitialBalance > 0.0) ? propInitialBalance : currentBalance;
      if(m_initialBalance <= 0.0)
         m_initialBalance = currentBalance;

      //--- peak seeded from the deposit, NEVER from current equity
      m_peakEquity = m_initialBalance;
      m_peakBalance = m_initialBalance;
      m_dayStartBalance = currentBalance;
      m_lastDay = HudiDayIndex(TimeCurrent());
      m_maxDDBreach = false;
      m_dailyBreach = false;
      m_seeded = true;

      HudiLogInfo(StringFormat("PropFirm INIT: deposit baseline=%.2f, peakEquity=%.2f, maxDD=%.2f%%, daily=%.2f%%, ddLevel=%.2f",
                               m_initialBalance, m_peakEquity, m_maxDDPct, m_dailyLossPct, DDLevel()));
   }

   //+---------------------------------------------------------------+
   //| Restore from persisted state (reload/restart).                |
   //| The baseline is restored from the file, NOT from equity.       |
   //| If the user has since changed PropInitialBalance > 0,          |
   //| re-apply it (user override wins over saved file).             |
   //+---------------------------------------------------------------+
   void Restore(const double savedInitialBalance, const double savedPeakEquity,
                const double savedPeakBalance, const double savedDayStart,
                const int savedDay, const double propInitialBalance,
                const double currentBalance, const double currentEquity,
                const double dailyLossPct, const double maxDDPct, const int ddType,
                const string firm, const double targetPct)
   {
      m_firm = firm;
      m_dailyLossPct = dailyLossPct;
      m_maxDDPct = maxDDPct;
      m_ddType = ddType;
      m_targetPct = targetPct;

      m_initialBalance = savedInitialBalance;
      if(propInitialBalance > 0.0)
         m_initialBalance = propInitialBalance;   // explicit re-apply of user deposit
      if(m_initialBalance <= 0.0)
         m_initialBalance = currentBalance;

      //--- peak restored, never below baseline, never below 0
      m_peakEquity = MathMax(savedPeakEquity, m_initialBalance);
      m_peakBalance = MathMax(savedPeakBalance, m_initialBalance);

      m_dayStartBalance = savedDayStart;
      if(m_dayStartBalance <= 0.0)
         m_dayStartBalance = currentBalance;
      m_lastDay = savedDay;
      if(m_lastDay <= 0)
         m_lastDay = HudiDayIndex(TimeCurrent());

      m_seeded = true;

      HudiLogInfo(StringFormat("PropFirm RESTORED: baseline=%.2f peakEq=%.2f dayStart=%.2f ddLevel=%.2f liveEq=%.2f",
                               m_initialBalance, m_peakEquity, m_dayStartBalance, DDLevel(), currentEquity));
   }

   bool IsSeeded() const { return m_seeded; }

   //+---------------------------------------------------------------+
   //| Daily rollover: day start = current balance, clear daily flag |
   //+---------------------------------------------------------------+
   void OnNewDayIfNeeded(const double balance)
   {
      int d = HudiDayIndex(TimeCurrent());
      if(d != m_lastDay)
      {
         m_lastDay = d;
         m_dayStartBalance = balance;
         m_dailyBreach = false;
         HudiLogInfo("New trading day, dayStartBalance=" + DoubleToString(balance, 2));
      }
   }

   //+---------------------------------------------------------------+
   //| Refresh peaks and evaluate breach flags each tick.            |
   //| Peaks only go UP (trailing types); STATIC always uses the     |
   //| frozen deposit baseline.                                      |
   //+---------------------------------------------------------------+
   void Update(const double equity, const double balance)
   {
      if(!m_seeded)
         return;

      if(equity > m_peakEquity)
         m_peakEquity = equity;
      if(balance > m_peakBalance)
         m_peakBalance = balance;

      //--- MAX DD check (0 = disabled)
      if(m_maxDDPct > 0.0)
      {
         double level = DDLevel();
         m_maxDDBreach = (equity < level);
      }
      else
         m_maxDDBreach = false;

      //--- DAILY loss check (0 = disabled)
      if(m_dailyLossPct > 0.0)
      {
         double dailyLevel = m_dayStartBalance * (1.0 - m_dailyLossPct / 100.0);
         m_dailyBreach = (equity < dailyLevel);
      }
      else
         m_dailyBreach = false;
   }

   //+---------------------------------------------------------------+
   //| Exact max DD breach level for the configured DD type          |
   //+---------------------------------------------------------------+
   double DDBase() const
   {
      double base = m_initialBalance;
      if(m_ddType == DD_EQUITY_TRAILING)  base = m_peakEquity;
      if(m_ddType == DD_BALANCE_TRAILING) base = m_peakBalance;
      return base;
   }

   double DDLevel() const
   {
      if(m_maxDDPct <= 0.0)
         return 0.0;   // disabled
      return DDBase() * (1.0 - m_maxDDPct / 100.0);
   }

   //+---------------------------------------------------------------+
   //| Current DD percent (>=0). Equity above baseline = 0 (profit).  |
   //+---------------------------------------------------------------+
   double CurrentDDPct(const double equity) const
   {
      if(m_maxDDPct <= 0.0)
         return 0.0;
      double base = m_initialBalance;
      if(m_ddType == DD_EQUITY_TRAILING)  base = m_peakEquity;
      if(m_ddType == DD_BALANCE_TRAILING)  base = m_peakBalance;
      if(equity >= base)
         return 0.0;   // in profit, no drawdown
      return (base - equity) / base * 100.0;
   }

   //+---------------------------------------------------------------+
   //| Money remaining before max DD breach                           |
   //+---------------------------------------------------------------+
   double MaxDDRemaining(const double equity) const
   {
      if(m_maxDDPct <= 0.0)
         return 0.0;
      return equity - DDLevel();
   }

   //+---------------------------------------------------------------+
   //| Money remaining before daily loss breach                      |
   //+---------------------------------------------------------------+
   double DailyRemaining(const double equity) const
   {
      if(m_dailyLossPct <= 0.0)
         return 0.0;
      double lvl = m_dayStartBalance * (1.0 - m_dailyLossPct / 100.0);
      return equity - lvl;
   }

   double DailyBreachLevel() const
   {
      if(m_dailyLossPct <= 0.0)
         return 0.0;
      return m_dayStartBalance * (1.0 - m_dailyLossPct / 100.0);
   }

   //+---------------------------------------------------------------+
   //| Profit target progress: (equity - deposit) / deposit           |
   //+---------------------------------------------------------------+
   double TargetProgressPct(const double equity) const
   {
      if(m_initialBalance <= 0.0)
         return 0.0;
      return (equity - m_initialBalance) / m_initialBalance * 100.0;
   }
   double TargetPct() const { return m_targetPct; }

   //+---------------------------------------------------------------+
   //| Terminal status                                                |
   //+---------------------------------------------------------------+
   bool IsTradingAllowed() const
   {
      return !(m_maxDDBreach || m_dailyBreach);
   }

   string BlockReason() const
   {
      if(m_maxDDBreach)
         return "PROP MAX DD BREACH";
      if(m_dailyBreach)
         return "PROP DAILY LOSS BREACH";
      return "";
   }

   //+---------------------------------------------------------------+
   //| Manual reset (RESET BREACH button). Only clears flags; the    |
   //| baseline and peaks stay frozen.                                |
   //+---------------------------------------------------------------+
   void ResetBreach(const double equity, const double balance)
   {
      m_maxDDBreach = false;
      m_dailyBreach = false;
      //--- re-evaluate immediately: reset only sticks if equity is back above levels
      Update(equity, balance);
      HudiLogInfo("PropFirm breach flags reset (re-evaluated against frozen baseline)");
   }

   //+---------------------------------------------------------------+
   //| Getters                                                        |
   //+---------------------------------------------------------------+
   string Firm() const { return m_firm; }
   double InitialBalance() const { return m_initialBalance; }
   double PeakEquity() const { return m_peakEquity; }
   double PeakBalance() const { return m_peakBalance; }
   double DayStartBalance() const { return m_dayStartBalance; }
   double DailyLossPct() const { return m_dailyLossPct; }
   double MaxDDPct() const { return m_maxDDPct; }
   int    DDType() const { return m_ddType; }
   bool   MaxDDBreached() const { return m_maxDDBreach; }
   bool   DailyBreached() const { return m_dailyBreach; }
   int    LastDay() const { return m_lastDay; }

   //+---------------------------------------------------------------+
   //| Fill persistence struct                                        |
   //+---------------------------------------------------------------+
   void FillState(SStateData &st)
   {
      st.initialBalance = m_initialBalance;
      st.peakEquity = m_peakEquity;
      st.peakBalance = m_peakBalance;
      st.dayStartBalance = m_dayStartBalance;
      st.lastDay = m_lastDay;
      string firm = (m_firm == "" ? "HUDI" : m_firm);
      StringToCharArray(firm, st.firmName, 0, 31);
   }
};

#endif // __HUDI_V3_PROPFIRM_MQH__
