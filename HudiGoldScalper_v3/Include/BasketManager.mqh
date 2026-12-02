//+------------------------------------------------------------------+
//| BasketManager.mqh - one 10-position basket, money-based exits    |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_BASKETMANAGER_MQH__
#define __HUDI_V3_BASKETMANAGER_MQH__

#include "Types.mqh"
#include "Logger.mqh"
#include "BasketExecutor.mqh"

//--- exit codes
#define BASKET_EXIT_NONE 0
#define BASKET_EXIT_TP   1
#define BASKET_EXIT_SL   2
#define BASKET_EXIT_TIME 3

class CBasketManager
{
private:
   CBasketExecutor *m_ex;
   int    m_id;
   int    m_direction;      // 1 buy, -1 sell, 0 none
   int    m_orderCount;     // target positions (10)
   double m_lotPerTrade;
   datetime m_openTime;
   bool   m_active;
   double m_tpMoney;        // BasketTP_Money
   double m_slMoney;        // BasketSL_Money (negative)
   int    m_maxMinutes;     // 0 = disabled
   datetime m_openAttemptStart;

public:
   void Init(CBasketExecutor *ex, const int orderCount,
             const double tpMoney, const double slMoney, const int maxMinutes)
   {
      m_ex = ex;
      m_orderCount = orderCount;
      m_tpMoney = tpMoney;
      m_slMoney = slMoney;
      m_maxMinutes = maxMinutes;
      m_id = 0;
      m_direction = 0;
      m_lotPerTrade = 0.0;
      m_openTime = 0;
      m_active = false;
      m_openAttemptStart = 0;
   }

   //+---------------------------------------------------------------+
   //| Start a new basket                                             |
   //+---------------------------------------------------------------+
   void StartBasket(const int id, const int dir, const double lotPer,
                    const datetime now, const double equity)
   {
      m_id = id;
      m_direction = dir;
      m_lotPerTrade = lotPer;
      m_openTime = now;
      m_active = true;
      m_openAttemptStart = now;
      HudiLogInfo(StringFormat("BASKET #%d START %s x%d @ %.2f lot/pos (equity %.2f)",
                               m_id, (dir > 0 ? "BUY" : "SELL"), m_orderCount,
                               lotPer, equity));
   }

   //+---------------------------------------------------------------+
   //| Adopt an existing open basket after EA restart                 |
   //+---------------------------------------------------------------+
   void AdoptExisting(const int id, const int dir, const double lotPer,
                      const datetime earliestOpen)
   {
      m_id = id;
      m_direction = dir;
      m_lotPerTrade = lotPer;
      m_openTime = earliestOpen;
      m_active = true;
      m_openAttemptStart = earliestOpen;
      HudiLogInfo("BASKET #" + IntegerToString(id) + " adopted from open positions");
   }

   void EndBasket()
   {
      m_active = false;
      m_direction = 0;
   }

   bool     IsActive() const { return m_active; }
   int      Id() const { return m_id; }
   int      Direction() const { return m_direction; }
   int      OrderCount() const { return m_orderCount; }
   double   LotPerTrade() const { return m_lotPerTrade; }
   datetime OpenTime() const { return m_openTime; }
   double   TPMoney() const { return m_tpMoney; }
   double   SLMoney() const { return m_slMoney; }

   //--- live counts
   int OpenCount() const
   {
      if(m_ex == NULL) return 0;
      return m_ex.CountByMagic(m_direction);
   }
   double FloatingPL() const
   {
      if(m_ex == NULL) return 0.0;
      return m_ex.FloatingPL();
   }
   double TotalLots() const
   {
      if(m_ex == NULL) return 0.0;
      return m_ex.TotalLots();
   }
   bool AllOpened() const
   {
      return OpenCount() >= m_orderCount;
   }

   //--- how many more positions to send
   int MissingPositions() const
   {
      int have = OpenCount();
      if(have >= m_orderCount)
         return 0;
      return m_orderCount - have;
   }

   //+---------------------------------------------------------------+
   //| Minutes the basket has been open                               |
   //+---------------------------------------------------------------+
   int HoldingMinutes() const
   {
      if(m_openTime == 0)
         return 0;
      return (int)((TimeCurrent() - m_openTime) / 60);
   }

   //+---------------------------------------------------------------+
   //| Exit decision: 0 none, 1 TP, 2 SL, 3 time                       |
   //+---------------------------------------------------------------+
   int ExitCheck() const
   {
      double pl = FloatingPL();
      if(m_tpMoney > 0.0 && pl >= m_tpMoney)
         return BASKET_EXIT_TP;
      if(m_slMoney < 0.0 && pl <= m_slMoney)
         return BASKET_EXIT_SL;
      if(m_maxMinutes > 0 && HoldingMinutes() >= m_maxMinutes)
         return BASKET_EXIT_TIME;
      return BASKET_EXIT_NONE;
   }

   //+---------------------------------------------------------------+
   //| Give up opening after this many seconds with partial basket     |
   //+---------------------------------------------------------------+
   bool OpenTimedOut() const
   {
      if(!m_active || AllOpened())
         return false;
      if(m_openAttemptStart == 0)
         return false;
      return (TimeCurrent() - m_openAttemptStart) > 90;
   }
};

#endif // __HUDI_V3_BASKETMANAGER_MQH__
