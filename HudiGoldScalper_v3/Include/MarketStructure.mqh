//+------------------------------------------------------------------+
//| MarketStructure.mqh - swing highs/lows and trend structure        |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_MARKETSTRUCTURE_MQH__
#define __HUDI_V3_MARKETSTRUCTURE_MQH__

#include "Types.mqh"
#include "Logger.mqh"

class CMarketStructure
{
private:
   string          m_symbol;
   ENUM_TIMEFRAMES m_tf;
   int             m_trend;        // 1 bull, -1 bear, 0 range
   string          m_label;        // "HH/HL", "LH/LL", "RANGE"
   double          m_lastSwingHigh;
   double          m_prevSwingHigh;
   double          m_lastSwingLow;
   double          m_prevSwingLow;
   datetime        m_lastUpdateBar;

public:
   void Init(const string symbol, const ENUM_TIMEFRAMES tf)
   {
      m_symbol = symbol;
      m_tf = tf;
      m_trend = 0;
      m_label = "RANGE";
      m_lastSwingHigh = 0.0;
      m_prevSwingHigh = 0.0;
      m_lastSwingLow = 0.0;
      m_prevSwingLow = 0.0;
      m_lastUpdateBar = 0;
   }

   //+---------------------------------------------------------------+
   //| Detect swings: bar i is swing high if its high beats the       |
   //| two bars on each side. Scan last 80 completed bars.            |
   //+---------------------------------------------------------------+
   void Update()
   {
      //--- only recompute once per completed bar
      datetime cur = iTime(m_symbol, m_tf, 0);
      if(cur == m_lastUpdateBar)
         return;
      m_lastUpdateBar = cur;

      double highs[];
      double lows[];
      int count = 80;
      if(CopyHigh(m_symbol, m_tf, 0, count + 3, highs) < count + 3) return;
      if(CopyLow(m_symbol, m_tf, 0, count + 3, lows) < count + 3) return;
      // highs[0] is the most recent bar (shift 0). Copy* returns series-ordered? No:
      // CopyHigh copies oldest->newest into array, so index 0 = oldest of the block.
      // ArraySetAsSeries to make index = shift.
      ArraySetAsSeries(highs, true);
      ArraySetAsSeries(lows, true);

      double swingHighs[8];
      double swingLows[8];
      int nH = 0, nL = 0;

      for(int i = 3; i <= count && (nH < 2 || nL < 2); i++)
      {
         if(nH < 2 &&
            highs[i] > highs[i + 1] && highs[i] > highs[i + 2] &&
            highs[i] > highs[i - 1] && highs[i] > highs[i - 2])
         {
            if(nH == 0) m_lastSwingHigh = highs[i];
            else if(nH == 1 && MathAbs(highs[i] - m_lastSwingHigh) > 0) m_prevSwingHigh = highs[i];
            if(nH < 2) { swingHighs[nH] = highs[i]; nH++; }
         }
         if(nL < 2 &&
            lows[i] < lows[i + 1] && lows[i] < lows[i + 2] &&
            lows[i] < lows[i - 1] && lows[i] < lows[i - 2])
         {
            swingLows[nL] = lows[i];
            nL++;
         }
      }

      if(nH >= 2)
      {
         m_lastSwingHigh = swingHighs[0];
         m_prevSwingHigh = swingHighs[1];
      }
      if(nL >= 2)
      {
         m_lastSwingLow = swingLows[0];
         m_prevSwingLow = swingLows[1];
      }

      if(nH >= 2 && nL >= 2)
      {
         bool hh = (m_lastSwingHigh > m_prevSwingHigh);
         bool hl = (m_lastSwingLow > m_prevSwingLow);
         bool lh = (m_lastSwingHigh < m_prevSwingHigh);
         bool ll = (m_lastSwingLow < m_prevSwingLow);

         if(hh && hl)      { m_trend = 1;  m_label = "HH/HL BULL"; }
         else if(lh && ll) { m_trend = -1; m_label = "LH/LL BEAR"; }
         else              { m_trend = 0;  m_label = "RANGE/MIXED"; }
      }
   }

   int Trend() const { return m_trend; }
   string Label() const { return m_label; }
   double LastSwingHigh() const { return m_lastSwingHigh; }
   double PrevSwingHigh() const { return m_prevSwingHigh; }
   double LastSwingLow() const { return m_lastSwingLow; }
   double PrevSwingLow() const { return m_prevSwingLow; }
};

#endif // __HUDI_V3_MARKETSTRUCTURE_MQH__
