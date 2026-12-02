//+------------------------------------------------------------------+
//| SignalEngine.mqh - SCALPER mode (default) and INTELLIGENT mode   |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_SIGNALENGINE_MQH__
#define __HUDI_V3_SIGNALENGINE_MQH__

#include "Types.mqh"
#include "Logger.mqh"
#include "MarketAnalyzer.mqh"
#include "MarketStructure.mqh"

class CSignalEngine
{
private:
   CMarketAnalyzer  *m_an;
   CMarketStructure *m_ms;
   bool             m_scalperMode;
   bool             m_intrabar;
   double           m_rsiOB;        // ScalpRSI_Overbought
   double           m_rsiOS;        // ScalpRSI_Oversold
   double           m_minBody;      // ScalpMinCandleBodyPct
   double           m_minAdx;       // ScalpMinADX (0 = disabled)
   int              m_minScore;     // MinConfluenceScore
   bool             m_useStructure;

   int              m_lastDir;
   double           m_lastScore;
   string           m_lastReason;

public:
   void Init(CMarketAnalyzer *an, CMarketStructure *ms,
             const bool scalperMode, const bool intrabar,
             const double rsiOB, const double rsiOS,
             const double minBody, const double minAdx,
             const int minScore, const bool useStructure)
   {
      m_an = an;
      m_ms = ms;
      m_scalperMode = scalperMode;
      m_intrabar = intrabar;
      m_rsiOB = rsiOB;
      m_rsiOS = rsiOS;
      m_minBody = minBody;
      m_minAdx = minAdx;
      m_minScore = minScore;
      m_useStructure = useStructure;
      m_lastDir = 0;
      m_lastScore = 0.0;
      m_lastReason = "init";
   }

   //+---------------------------------------------------------------+
   //| Run the signal evaluation, results via getters               |
   //+---------------------------------------------------------------+
   void Evaluate()
   {
      m_lastDir = 0;
      m_lastScore = 0.0;
      m_lastReason = "";

      if(m_an == NULL)
      {
         m_lastReason = "no analyzer";
         return;
      }

      int shift = m_intrabar ? 0 : 1;
      double ef = m_an.EMAFast(shift);
      double es = m_an.EMASlow(shift);
      if(ef <= 0.0 || es <= 0.0)
      {
         m_lastReason = "EMA data pending";
         return;
      }

      int bias = 0;
      if(ef > es) bias = 1;
      else if(ef < es) bias = -1;
      if(bias == 0)
      {
         m_lastReason = "EMA flat";
         return;
      }

      int candle = m_an.CandleDir(shift);
      double rsi = m_an.RSI(0);
      double adx = m_an.ADX(0);
      double body = m_an.BodyPct(shift);

      //--- rsi bounds are always positive in config; sensible floor
      double ob = (m_rsiOB > 50.0) ? m_rsiOB : 100.0;
      double os = (m_rsiOS < 50.0 && m_rsiOS > 0.0) ? m_rsiOS : 0.0;

      //==============================================================
      // SCALPER MODE - EMA alignment + candle + RSI, fires every
      // qualifying bar, no score gate.
      //==============================================================
      if(m_scalperMode)
      {
         if(candle != bias)          { m_lastReason = "candle mismatch";    return; }
         if(bias > 0 && rsi >= ob)   { m_lastReason = "RSI overbought";      return; }
         if(bias < 0 && rsi <= os)   { m_lastReason = "RSI oversold";       return; }
         if(body < m_minBody)        { m_lastReason = "body too small";     return; }
         if(adx < m_minAdx)          { m_lastReason = "ADX too low";        return; }

         m_lastDir = bias;
         m_lastScore = 4.0;
         m_lastReason = (bias > 0) ? "SCALP BUY" : "SCALP SELL";
         return;
      }

      //==============================================================
      // INTELLIGENT MODE - 7 factor confluence
      //==============================================================
      double score = 0.0;
      string why = "";

      // 1. EMA alignment (true by construction, direction comes from it)
      score += 1.0;

      // 2. candle confirmation
      if(candle == bias) score += 1.0; else why += "candle-x ";

      // 3. RSI has room
      if((bias > 0 && rsi < ob) || (bias < 0 && rsi > os)) score += 1.0; else why += "rsi-x ";

      // 4. ADX strength
      double adxNeed = MathMax(m_minAdx, 20.0);
      if(adx >= adxNeed) score += 1.0; else why += "adx-x ";

      // 5. market structure
      if(m_ms == NULL || !m_useStructure || m_ms.Trend() == bias)
         score += 1.0;
      else
         why += "struct-x ";

      // 6. MACD alignment
      double macdM = m_an.MACDMain(0);
      double macdS = m_an.MACDSignal(0);
      if((bias > 0 && macdM > macdS) || (bias < 0 && macdM < macdS)) score += 1.0; else why += "macd-x ";

      // 7. CCI alignment
      double cci = m_an.CCI(0);
      if((bias > 0 && cci > 0.0) || (bias < 0 && cci < 0.0)) score += 1.0; else why += "cci-x ";

      m_lastScore = score;
      m_lastReason = "score " + DoubleToString(score, 0) + "/7 " + why;

      if(score >= (double)m_minScore)
         m_lastDir = bias;
      else
         m_lastDir = 0;
   }

   int Direction() const { return m_lastDir; }
   double Score() const { return m_lastScore; }
   string Reason() const { return m_lastReason; }

   string ModeText() const { return m_scalperMode ? "SCALPER" : "INTELLIGENT"; }
};

#endif // __HUDI_V3_SIGNALENGINE_MQH__
