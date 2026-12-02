//+------------------------------------------------------------------+
//| LotProgression.mqh - cycle based lot sizing                       |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_LOTPROGRESSION_MQH__
#define __HUDI_V3_LOTPROGRESSION_MQH__

#include "Types.mqh"
#include "Logger.mqh"

class CLotProgression
{
private:
   string m_symbol;
   double m_initialLot;
   double m_lotIncrement;
   double m_maxPerTrade;
   double m_maxTotalBasket;
   int    m_maxCycle;
   int    m_mode;             // ENUM_PROG_MODE
   bool   m_resetAfterLoss;
   int    m_cycle;            // 1-based

   //+---------------------------------------------------------------+
   //| Normalize lot to broker volume constraints                    |
   //+---------------------------------------------------------------+
   double NormalizeLot(double lot) const
   {
      double step = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_STEP);
      double vmin = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MIN);
      double vmax = SymbolInfoDouble(m_symbol, SYMBOL_VOLUME_MAX);
      if(step <= 0.0) step = 0.01;
      if(vmax <= 0.0) vmax = 100.0;
      lot = MathFloor(lot / step + 0.5) * step;
      if(lot < vmin) lot = vmin;
      if(lot > vmax) lot = vmax;
      //--- cap at max per trade
      if(m_maxPerTrade > 0.0 && lot > m_maxPerTrade)
         lot = m_maxPerTrade;
      //--- re-align to step after capping
      lot = MathFloor(lot / step + 0.5) * step;
      if(lot < vmin)
         lot = 0.0;   // cannot trade
      return lot;
   }

public:
   void Init(const string symbol, const double initialLot, const double increment,
             const double maxPerTrade, const double maxTotalBasket,
             const int maxCycle, const int mode, const bool resetAfterLoss,
             const int startCycle = 1)
   {
      m_symbol = symbol;
      m_initialLot = initialLot;
      m_lotIncrement = increment;
      m_maxPerTrade = maxPerTrade;
      m_maxTotalBasket = maxTotalBasket;
      m_maxCycle = (maxCycle < 1 ? 1 : maxCycle);
      m_mode = mode;
      m_resetAfterLoss = resetAfterLoss;
      m_cycle = (startCycle < 1 ? 1 : startCycle);
   }

   //+---------------------------------------------------------------+
   //| Lot per position for current cycle, respecting total cap      |
   //+---------------------------------------------------------------+
   double LotPerTrade(const int orderCount) const
   {
      if(orderCount <= 0)
         return 0.0;
      double lot = m_initialLot + (double)(m_cycle - 1) * m_lotIncrement;
      if(lot <= 0.0)
         return 0.0;
      //--- total basket cap
      if(m_maxTotalBasket > 0.0)
      {
         double maxPer = m_maxTotalBasket / (double)orderCount;
         if(lot > maxPer)
            lot = maxPer;
      }
      double norm = NormalizeLot(lot);
      return norm;
   }

   //+---------------------------------------------------------------+
   //| Advance/reset the cycle after a basket closes                 |
   //+---------------------------------------------------------------+
   void OnBasketResult(const double basketPL)
   {
      int before = m_cycle;
      if(m_mode == PROG_FIXED)
      {
         // never changes
      }
      else if(m_mode == PROG_ALWAYS)
      {
         if(basketPL > 0.0)
            m_cycle++;
         else if(m_resetAfterLoss)
            m_cycle = 1;
      }
      else // PROG_PROFIT_ONLY
      {
         if(basketPL > 0.0)
            m_cycle++;
         else if(m_resetAfterLoss)
            m_cycle = 1;
      }
      if(m_cycle > m_maxCycle)
         m_cycle = m_maxCycle;
      if(m_cycle < 1)
         m_cycle = 1;
      if(before != m_cycle)
         HudiLogInfo("Lot progression cycle " + IntegerToString(before) +
                     " -> " + IntegerToString(m_cycle));
   }

   void ForceCycle(const int c)
   {
      m_cycle = (c < 1 ? 1 : (c > m_maxCycle ? m_maxCycle : c));
   }

   int Cycle() const { return m_cycle; }
   int MaxCycle() const { return m_maxCycle; }
   double InitialLot() const { return m_initialLot; }
   double Increment() const { return m_lotIncrement; }
};

#endif // __HUDI_V3_LOTPROGRESSION_MQH__
