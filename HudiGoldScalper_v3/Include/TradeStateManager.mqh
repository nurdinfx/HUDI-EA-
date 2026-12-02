//+------------------------------------------------------------------+
//| TradeStateManager.mqh - state machine, stats, cooldown, cycles   |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_TRADESTATE_MQH__
#define __HUDI_V3_TRADESTATE_MQH__

#include "Types.mqh"
#include "Logger.mqh"

class CTradeStateManager
{
private:
   int      m_state;
   datetime m_cooldownUntil;
   int      m_wins;
   int      m_losses;
   int      m_totalBaskets;
   int      m_consecutiveLosses;
   int      m_cyclesToday;
   int      m_lastDay;
   double   m_lastBasketPL;
   double   m_cumPL;
   int      m_nextBasketId;

public:
   void Init()
   {
      m_state = STATE_WAIT_FOR_SIGNAL;
      m_cooldownUntil = 0;
      m_wins = 0;
      m_losses = 0;
      m_totalBaskets = 0;
      m_consecutiveLosses = 0;
      m_cyclesToday = 0;
      m_lastDay = HudiDayIndex(TimeCurrent());
      m_lastBasketPL = 0.0;
      m_cumPL = 0.0;
      m_nextBasketId = 1;
   }

   void SetState(const int s)
   {
      if(s != m_state)
      {
         m_state = s;
         HudiLogInfo("STATE -> " + HudiStateName(s));
      }
   }

   int  State() const { return m_state; }
   string StateText() const { return HudiStateName(m_state); }

   //--- cooldown
   void StartCooldown(const int seconds)
   {
      m_cooldownUntil = TimeCurrent() + seconds;
   }
   bool CooldownElapsed() const
   {
      return (TimeCurrent() >= m_cooldownUntil);
   }
   datetime CooldownUntil() const { return m_cooldownUntil; }
   int CooldownSecondsLeft() const
   {
      long left = (long)m_cooldownUntil - (long)TimeCurrent();
      if(left < 0) left = 0;
      return (int)left;
   }

   //--- daily rollover
   void DayRollover()
   {
      int d = HudiDayIndex(TimeCurrent());
      if(d != m_lastDay)
      {
         m_lastDay = d;
         m_cyclesToday = 0;
      }
   }
   int Today() const { return m_lastDay; }

   //--- basket results
   void OnBasketClosed(const double pl)
   {
      m_totalBaskets++;
      m_lastBasketPL = pl;
      m_cumPL += pl;
      m_cyclesToday++;
      if(pl > 0.0)
      {
         m_wins++;
         m_consecutiveLosses = 0;
      }
      else
      {
         m_losses++;
         m_consecutiveLosses++;
      }
      HudiLogInfo(StringFormat("BASKET CLOSED pl=%.2f cumPL=%.2f W/L=%d/%d consecLoss=%d",
                                pl, m_cumPL, m_wins, m_losses, m_consecutiveLosses));
   }

   int NextBasketId() { return m_nextBasketId++; }

   //--- stats
   int Wins() const { return m_wins; }
   int Losses() const { return m_losses; }
   int TotalBaskets() const { return m_totalBaskets; }
   int ConsecutiveLosses() const { return m_consecutiveLosses; }
   int CyclesToday() const { return m_cyclesToday; }
   double LastBasketPL() const { return m_lastBasketPL; }
   double CumulativePL() const { return m_cumPL; }

   double WinRate() const
   {
      int n = m_wins + m_losses;
      if(n <= 0)
         return 0.0;
      return (double)m_wins / (double)n * 100.0;
   }

   //--- persistence
   void FillState(SStateData &st)
   {
      st.eaState = m_state;
      st.wins = m_wins;
      st.losses = m_losses;
      st.totalBaskets = m_totalBaskets;
      st.consecutiveLosses = m_consecutiveLosses;
      st.cyclesToday = m_cyclesToday;
      st.lastDay = m_lastDay;
      st.lastBasketPL = m_lastBasketPL;
      st.cumPL = m_cumPL;
   }

   void RestoreFromState(const SStateData &st)
   {
      m_wins = st.wins;
      m_losses = st.losses;
      m_totalBaskets = st.totalBaskets;
      m_consecutiveLosses = st.consecutiveLosses;
      m_cyclesToday = st.cyclesToday;
      m_lastDay = st.lastDay;
      m_lastBasketPL = st.lastBasketPL;
      m_cumPL = st.cumPL;
      m_state = STATE_WAIT_FOR_SIGNAL;
      m_nextBasketId = st.totalBaskets + 1;
   }
};

#endif // __HUDI_V3_TRADESTATE_MQH__
