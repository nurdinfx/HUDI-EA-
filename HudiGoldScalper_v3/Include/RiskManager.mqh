//+------------------------------------------------------------------+
//| RiskManager.mqh - EA level risk gates                             |
//| All equity drawdown checks use the frozen deposit baseline       |
//| (or peak seeded from it), never a re-seeded equity value.        |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_RISKMGR_MQH__
#define __HUDI_V3_RISKMGR_MQH__

#include "Types.mqh"
#include "Logger.mqh"
#include "PropFirmManager.mqh"

class CRiskManager
{
private:
   CPropFirmManager *m_prop;
   double m_maxDailyLossPct;      // 0 = disabled
   double m_maxEquityDDPct;      // 0 = disabled
   int    m_maxCyclesPerDay;      // 0 = disabled
   int    m_maxConsecutiveLosses;// 0 = disabled
   double m_minFreeMarginPct;    // 0 = disabled
   string m_lastBlockReason;

public:
   void Init(CPropFirmManager *prop, const double maxDailyLossPct,
             const double maxEquityDDPct, const int maxCyclesPerDay,
             const int maxConsecutiveLosses, const double minFreeMarginPct)
   {
      m_prop = prop;
      m_maxDailyLossPct = maxDailyLossPct;
      m_maxEquityDDPct = maxEquityDDPct;
      m_maxCyclesPerDay = maxCyclesPerDay;
      m_maxConsecutiveLosses = maxConsecutiveLosses;
      m_minFreeMarginPct = minFreeMarginPct;
      m_lastBlockReason = "";
   }

   //+---------------------------------------------------------------+
   //| Full gate check. Returns true when a new basket may open.     |
   //+---------------------------------------------------------------+
   bool CheckTradingAllowed(const double equity, const double balance,
                            const double freeMargin, const int cyclesToday,
                            const int consecutiveLosses)
   {
      m_lastBlockReason = "";

      //--- prop firm gates first (frozen baseline logic lives there)
      if(m_prop != NULL && !m_prop.IsTradingAllowed())
      {
         m_lastBlockReason = m_prop.BlockReason();
         return false;
      }

      //--- EA daily loss from day start balance
      if(m_maxDailyLossPct > 0.0 && m_prop != NULL)
      {
         double dayStart = m_prop.DayStartBalance();
         if(dayStart > 0.0)
         {
            double lvl = dayStart * (1.0 - m_maxDailyLossPct / 100.0);
            if(equity < lvl)
            {
               m_lastBlockReason = "EA DAILY LOSS LIMIT";
               return false;
            }
         }
      }

      //--- EA equity drawdown: uses Deposit baseline for DD_STATIC, or Peak for trailing
      if(m_maxEquityDDPct > 0.0 && m_prop != NULL)
      {
         double base = m_prop.DDBase();
         if(base > 0.0)
         {
            double lvl = base * (1.0 - m_maxEquityDDPct / 100.0);
            if(equity < lvl)
            {
               m_lastBlockReason = "EA EQUITY DD LIMIT";
               return false;
            }
         }
      }

      //--- cycles per day
      if(m_maxCyclesPerDay > 0 && cyclesToday >= m_maxCyclesPerDay)
      {
         m_lastBlockReason = "MAX CYCLES/DAY";
         return false;
      }

      //--- consecutive losses
      if(m_maxConsecutiveLosses > 0 && consecutiveLosses >= m_maxConsecutiveLosses)
      {
         m_lastBlockReason = "MAX CONSEC LOSSES";
         return false;
      }

      //--- free margin
      if(m_minFreeMarginPct > 0.0 && equity > 0.0)
      {
         double fmPct = freeMargin / equity * 100.0;
         if(fmPct < m_minFreeMarginPct)
         {
            m_lastBlockReason = "FREE MARGIN LOW";
            return false;
         }
      }

      return true;
   }

   string BlockReason() const { return m_lastBlockReason; }

   string StatusText()
   {
      if(m_lastBlockReason == "")
         return "OK";
      return m_lastBlockReason;
   }

   //+---------------------------------------------------------------+
   //| Equity DD percent for dashboard (0 when in profit)             |
   //+---------------------------------------------------------------+
   double EquityDDPct(const double equity) const
   {
      if(m_prop == NULL)
         return 0.0;
      double base = MathMax(m_prop.InitialBalance(), m_prop.PeakEquity());
      if(base <= 0.0 || equity >= base)
         return 0.0;
      return (base - equity) / base * 100.0;
   }
};

#endif // __HUDI_V3_RISKMGR_MQH__
