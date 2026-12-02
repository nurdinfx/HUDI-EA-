//+------------------------------------------------------------------+
//| BasketExecutor.mqh - order send/close via CTrade                 |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_BASKETEXECUTOR_MQH__
#define __HUDI_V3_BASKETEXECUTOR_MQH__

#include <Trade\Trade.mqh>
#include "Types.mqh"
#include "Logger.mqh"

class CBasketExecutor
{
private:
   CTrade m_trade;
   string m_symbol;
   long   m_magic;
   int    m_deviation;
   string m_lastError;

public:
   void Init(const string symbol, const long magic, const int deviation)
   {
      m_symbol = symbol;
      m_magic = magic;
      m_deviation = deviation;
      m_trade.SetExpertMagicNumber(magic);
      m_trade.SetDeviationInPoints(deviation);
      m_trade.SetAsyncMode(false);
      m_trade.LogLevel(LOG_LEVEL_ERRORS);
      HudiLogInfo("BasketExecutor init: " + symbol + " magic=" + IntegerToString((int)magic) +
                  " deviation=" + IntegerToString(deviation));
   }

   //+---------------------------------------------------------------+
   //| Open one market position. dir: 1 buy, -1 sell                  |
   //+---------------------------------------------------------------+
   bool OpenPosition(const int dir, const double lots, const string comment)
   {
      if(lots <= 0.0)
      {
         m_lastError = "lot<=0";
         return false;
      }
      bool ok = false;
      if(dir > 0)
         ok = m_trade.Buy(lots, m_symbol, 0.0, 0.0, 0.0, comment);
      else if(dir < 0)
         ok = m_trade.Sell(lots, m_symbol, 0.0, 0.0, 0.0, comment);
      else
      {
         m_lastError = "no direction";
         return false;
      }

      uint ret = m_trade.ResultRetcode();
      if(ok && (ret == TRADE_RETCODE_DONE || ret == TRADE_RETCODE_DONE_PARTIAL || ret == TRADE_RETCODE_PLACED))
         return true;

      m_lastError = "ret=" + IntegerToString((int)ret) + " " + m_trade.ResultRetcodeDescription();
      HudiLogWarn("OpenPosition failed: " + m_lastError);
      return false;
   }

   //+---------------------------------------------------------------+
   //| Close a single position by ticket                              |
   //+---------------------------------------------------------------+
   bool CloseTicket(const ulong ticket)
   {
      if(m_trade.PositionClose(ticket))
         return true;
      m_lastError = "close ret=" + IntegerToString((int)m_trade.ResultRetcode());
      HudiLogWarn("CloseTicket " + IntegerToString((long)ticket) + " failed: " + m_lastError);
      return false;
   }

   //+---------------------------------------------------------------+
   //| Close every position of this EA (magic + symbol)               |
   //+---------------------------------------------------------------+
   int CloseAllByMagic()
   {
      int closed = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(t == 0)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         if(m_trade.PositionClose(t))
            closed++;
         else
            HudiLogWarn("CloseAllByMagic: failed on ticket " + IntegerToString((long)t));
      }
      return closed;
   }

   //+---------------------------------------------------------------+
   //| Count open positions of this EA (optionally by direction)      |
   //+---------------------------------------------------------------+
   int CountByMagic(const int dir = 0)
   {
      int n = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(t == 0)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         if(dir > 0 && PositionGetInteger(POSITION_TYPE) != POSITION_TYPE_BUY)
            continue;
         if(dir < 0 && PositionGetInteger(POSITION_TYPE) != POSITION_TYPE_SELL)
            continue;
         n++;
      }
      return n;
   }

   //+---------------------------------------------------------------+
   //| Floating P/L of all EA positions                               |
   //+---------------------------------------------------------------+
   double FloatingPL()
   {
      double pl = 0.0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(t == 0)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         pl += PositionGetDouble(POSITION_PROFIT)
             + PositionGetDouble(POSITION_SWAP);
      }
      return pl;
   }

   //+---------------------------------------------------------------+
   //| Total lots of all EA positions                                 |
   //+---------------------------------------------------------------+
   double TotalLots()
   {
      double lots = 0.0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(t == 0)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         lots += PositionGetDouble(POSITION_VOLUME);
      }
      return lots;
   }

   //+---------------------------------------------------------------+
   //| Direction of EA positions (first found), 0 if none             |
   //+---------------------------------------------------------------+
   int BasketDirection()
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(t == 0)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            return 1;
         return -1;
      }
      return 0;
   }

   //+---------------------------------------------------------------+
   //| Earliest open time of EA positions (0 if none)                 |
   //+---------------------------------------------------------------+
   datetime EarliestOpenTime()
   {
      datetime best = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(t == 0)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
         if(best == 0 || ot < best)
            best = ot;
      }
      return best;
   }

   //+---------------------------------------------------------------+
   //| Per position volume of first EA position                       |
   //+---------------------------------------------------------------+
   double FirstPositionLots()
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(t == 0)
            continue;
         if(PositionGetInteger(POSITION_MAGIC) != m_magic)
            continue;
         if(PositionGetString(POSITION_SYMBOL) != m_symbol)
            continue;
         return PositionGetDouble(POSITION_VOLUME);
      }
      return 0.0;
   }

   //+---------------------------------------------------------------+
   //| Realized P/L of all closed deals since a timestamp            |
   //+---------------------------------------------------------------+
   double RealizedPLSince(const datetime from)
   {
      if(!HistorySelect(from, TimeCurrent() + 60))
         return 0.0;
      double pl = 0.0;
      int n = HistoryDealsTotal();
      for(int i = 0; i < n; i++)
      {
         ulong d = HistoryDealGetTicket(i);
         if(d == 0)
            continue;
         if(HistoryDealGetInteger(d, DEAL_MAGIC) != m_magic)
            continue;
         if(HistoryDealGetString(d, DEAL_SYMBOL) != m_symbol)
            continue;
         long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
         if(entry != DEAL_ENTRY_IN && entry != DEAL_ENTRY_OUT &&
            entry != DEAL_ENTRY_INOUT && entry != DEAL_ENTRY_OUT_BY)
            continue;
         pl += HistoryDealGetDouble(d, DEAL_PROFIT)
             + HistoryDealGetDouble(d, DEAL_SWAP)
             + HistoryDealGetDouble(d, DEAL_COMMISSION);
      }
      return pl;
   }

   string LastError() const { return m_lastError; }
   long Magic() const { return m_magic; }
   string Symbol() const { return m_symbol; }
};

#endif // __HUDI_V3_BASKETEXECUTOR_MQH__
