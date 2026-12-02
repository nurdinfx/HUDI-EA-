//+------------------------------------------------------------------+
//| MarketFilters.mqh - spread, session and directional filters      |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_MARKETFILTERS_MQH__
#define __HUDI_V3_MARKETFILTERS_MQH__

#include "Types.mqh"
#include "Logger.mqh"
#include "MarketAnalyzer.mqh"

class CMarketFilters
{
private:
   CMarketAnalyzer *m_an;
   double           m_maxSpread;
   bool             m_useSession;
   int              m_startHour;
   int              m_endHour;
   bool             m_useEma200;
   bool             m_useMacd;
   bool             m_useCci;

public:
   void Init(CMarketAnalyzer *an, const double maxSpread,
             const bool useSession, const int startHour, const int endHour,
             const bool useEma200, const bool useMacd, const bool useCci)
   {
      m_an = an;
      m_maxSpread = maxSpread;
      m_useSession = useSession;
      m_startHour = startHour;
      m_endHour = endHour;
      m_useEma200 = useEma200;
      m_useMacd = useMacd;
      m_useCci = useCci;
   }

   //+---------------------------------------------------------------+
   //| Spread within limit                                            |
   //+---------------------------------------------------------------+
   bool SpreadOK(double &currentSpread)
   {
      if(m_an == NULL)
         return false;
      currentSpread = m_an.SpreadPoints();
      if(m_maxSpread <= 0.0)
         return true;   // disabled
      return (currentSpread <= m_maxSpread);
   }

   //+---------------------------------------------------------------+
   //| Session window (server time hours, supports overnight wrap)   |
   //+---------------------------------------------------------------+
   bool SessionOK() const
   {
      if(!m_useSession)
         return true;
      MqlDateTime dt;
      TimeToStruct(TimeCurrent(), dt);
      int h = dt.hour;
      if(m_startHour <= m_endHour)
         return (h >= m_startHour && h < m_endHour);
      return (h >= m_startHour || h < m_endHour);
   }

   //+---------------------------------------------------------------+
   //| Directional filters: EMA200 / MACD / CCI                       |
   //+---------------------------------------------------------------+
   bool EMA200OK(const int dir) const
   {
      if(!m_useEma200 || m_an == NULL)
         return true;
      double p = m_an.Price();
      double e = m_an.EMA200(0);
      if(dir > 0) return (p > e);
      return (p < e);
   }

   bool MACDOK(const int dir) const
   {
      if(!m_useMacd || m_an == NULL)
         return true;
      double m = m_an.MACDMain(0);
      double s = m_an.MACDSignal(0);
      if(dir > 0) return (m > s);
      return (m < s);
   }

   bool CCIOK(const int dir) const
   {
      if(!m_useCci || m_an == NULL)
         return true;
      double c = m_an.CCI(0);
      if(dir > 0) return (c > -100.0);
      return (c < 100.0);
   }

   bool DirectionalOK(const int dir) const
   {
      return EMA200OK(dir) && MACDOK(dir) && CCIOK(dir);
   }

   //+---------------------------------------------------------------+
   //| Blocking reason text for dashboard                            |
   //+---------------------------------------------------------------+
   string BlockedReason(const int dir)
   {
      if(!SessionOK())
         return "SESSION";
      double sp = 0;
      if(!SpreadOK(sp))
         return "SPREAD " + DoubleToString(sp, 0);
      if(!EMA200OK(dir))
         return "EMA200";
      if(!MACDOK(dir))
         return "MACD";
      if(!CCIOK(dir))
         return "CCI";
      return "";
   }
};

#endif // __HUDI_V3_MARKETFILTERS_MQH__
