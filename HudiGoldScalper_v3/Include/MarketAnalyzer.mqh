//+------------------------------------------------------------------+
//| MarketAnalyzer.mqh - indicator handles and price data access     |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_MARKETANALYZER_MQH__
#define __HUDI_V3_MARKETANALYZER_MQH__

#include "Types.mqh"
#include "Logger.mqh"

class CMarketAnalyzer
{
private:
   string          m_symbol;
   ENUM_TIMEFRAMES m_tf;
   int             m_hEmaFast;
   int             m_hEmaSlow;
   int             m_hEma200;
   int             m_hRsi;
   int             m_hAdx;
   int             m_hAtr;
   int             m_hMacd;
   int             m_hCci;

   //--- read one buffer value
   double Buf(const int handle, const int bufIdx, const int shift)
   {
      if(handle == INVALID_HANDLE)
         return 0.0;
      double a[1];
      if(CopyBuffer(handle, bufIdx, shift, 1, a) != 1)
         return 0.0;
      return a[0];
   }

public:
   CMarketAnalyzer()
   {
      m_hEmaFast = INVALID_HANDLE;
      m_hEmaSlow = INVALID_HANDLE;
      m_hEma200 = INVALID_HANDLE;
      m_hRsi = INVALID_HANDLE;
      m_hAdx = INVALID_HANDLE;
      m_hAtr = INVALID_HANDLE;
      m_hMacd = INVALID_HANDLE;
      m_hCci = INVALID_HANDLE;
   }

   //+---------------------------------------------------------------+
   //| Create all indicator handles                                   |
   //+---------------------------------------------------------------+
   bool Init(const string symbol, const ENUM_TIMEFRAMES tf,
             const int emaFast, const int emaSlow, const int rsiPeriod,
             const int adxPeriod, const int atrPeriod,
             const int ema200Period, const int cciPeriod)
   {
      m_symbol = symbol;
      m_tf = tf;

      m_hEmaFast = iMA(symbol, tf, emaFast, 0, MODE_EMA, PRICE_CLOSE);
      m_hEmaSlow = iMA(symbol, tf, emaSlow, 0, MODE_EMA, PRICE_CLOSE);
      m_hEma200  = iMA(symbol, tf, ema200Period, 0, MODE_EMA, PRICE_CLOSE);
      m_hRsi     = iRSI(symbol, tf, rsiPeriod, PRICE_CLOSE);
      m_hAdx     = iADX(symbol, tf, adxPeriod);
      m_hAtr     = iATR(symbol, tf, atrPeriod);
      m_hMacd    = iMACD(symbol, tf, 12, 26, 9, PRICE_CLOSE);
      m_hCci     = iCCI(symbol, tf, cciPeriod, PRICE_TYPICAL);

      if(m_hEmaFast == INVALID_HANDLE || m_hEmaSlow == INVALID_HANDLE ||
         m_hEma200 == INVALID_HANDLE || m_hRsi == INVALID_HANDLE ||
         m_hAdx == INVALID_HANDLE || m_hAtr == INVALID_HANDLE ||
         m_hMacd == INVALID_HANDLE || m_hCci == INVALID_HANDLE)
      {
         HudiLogError("MarketAnalyzer: failed to create indicator handles, err=" +
                      IntegerToString(GetLastError()));
         return false;
      }
      HudiLogInfo("MarketAnalyzer initialized on " + symbol + " " + EnumToString(tf));
      return true;
   }

   void Deinit()
   {
      if(m_hEmaFast != INVALID_HANDLE) IndicatorRelease(m_hEmaFast);
      if(m_hEmaSlow != INVALID_HANDLE) IndicatorRelease(m_hEmaSlow);
      if(m_hEma200 != INVALID_HANDLE) IndicatorRelease(m_hEma200);
      if(m_hRsi != INVALID_HANDLE) IndicatorRelease(m_hRsi);
      if(m_hAdx != INVALID_HANDLE) IndicatorRelease(m_hAdx);
      if(m_hAtr != INVALID_HANDLE) IndicatorRelease(m_hAtr);
      if(m_hMacd != INVALID_HANDLE) IndicatorRelease(m_hMacd);
      if(m_hCci != INVALID_HANDLE) IndicatorRelease(m_hCci);
   }

   //--- indicator values
   double EMAFast(const int shift = 0)  { return Buf(m_hEmaFast, 0, shift); }
   double EMASlow(const int shift = 0)  { return Buf(m_hEmaSlow, 0, shift); }
   double EMA200(const int shift = 0)  { return Buf(m_hEma200, 0, shift); }
   double RSI(const int shift = 0)      { return Buf(m_hRsi, 0, shift); }
   double ADX(const int shift = 0)      { return Buf(m_hAdx, 0, shift); }   // buffer 0 = ADX main
   double ATR(const int shift = 0)      { return Buf(m_hAtr, 0, shift); }
   double MACDMain(const int shift = 0)   { return Buf(m_hMacd, 0, shift); }
   double MACDSignal(const int shift = 0) { return Buf(m_hMacd, 1, shift); }
   double CCI(const int shift = 0)      { return Buf(m_hCci, 0, shift); }

   //--- raw price data
   double Open(const int shift)   { return iOpen(m_symbol, m_tf, shift); }
   double High(const int shift)   { return iHigh(m_symbol, m_tf, shift); }
   double Low(const int shift)    { return iLow(m_symbol, m_tf, shift); }
   double Close(const int shift)  { return iClose(m_symbol, m_tf, shift); }

   double Price() const
   {
      return SymbolInfoDouble(m_symbol, SYMBOL_BID);
   }

   //--- candle direction: 1 bull, -1 bear, 0 doji
   int CandleDir(const int shift)
   {
      double o = iOpen(m_symbol, m_tf, shift);
      double c = iClose(m_symbol, m_tf, shift);
      if(c > o) return 1;
      if(c < o) return -1;
      return 0;
   }

   //--- candle body as percent of full range
   double BodyPct(const int shift)
   {
      double o = iOpen(m_symbol, m_tf, shift);
      double c = iClose(m_symbol, m_tf, shift);
      double h = iHigh(m_symbol, m_tf, shift);
      double l = iLow(m_symbol, m_tf, shift);
      double range = h - l;
      if(range <= 0.0)
         return 0.0;
      return MathAbs(c - o) / range * 100.0;
   }

   //--- current spread in points
   double SpreadPoints() const
   {
      double ask = SymbolInfoDouble(m_symbol, SYMBOL_ASK);
      double bid = SymbolInfoDouble(m_symbol, SYMBOL_BID);
      double pt = SymbolInfoDouble(m_symbol, SYMBOL_POINT);
      if(pt <= 0.0)
         return 0.0;
      return (ask - bid) / pt;
   }

   string Symbol() const { return m_symbol; }
   ENUM_TIMEFRAMES Timeframe() const { return m_tf; }
};

#endif // __HUDI_V3_MARKETANALYZER_MQH__
