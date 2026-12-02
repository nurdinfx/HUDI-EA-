//+------------------------------------------------------------------+
//| Types.mqh - shared enums, structs and helpers                     |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_TYPES_MQH__
#define __HUDI_V3_TYPES_MQH__

//--- EA state machine
enum ENUM_EA_STATE
{
   STATE_WAIT_FOR_SIGNAL = 0,
   STATE_CHECK_CONDITIONS = 1,
   STATE_CHECK_RISK = 2,
   STATE_OPENING_BASKET = 3,
   STATE_VERIFY_BASKET = 4,
   STATE_MANAGING_BASKET = 5,
   STATE_CLOSING_BASKET = 6,
   STATE_VERIFYING_CLOSURE = 7,
   STATE_UPDATE_CYCLE = 8,
   STATE_COOLDOWN = 9,
   STATE_EMERGENCY_STOP = 10
};

//--- lot progression modes
enum ENUM_PROG_MODE
{
   PROG_PROFIT_ONLY = 0,   // increase cycle only after profitable basket
   PROG_ALWAYS = 1,        // increase cycle after every basket
   PROG_FIXED = 2          // never increase cycle
};

//--- prop firm drawdown type
enum ENUM_DD_TYPE
{
   DD_STATIC = 0,           // measured from fixed initial balance
   DD_EQUITY_TRAILING = 1,  // measured from peak equity
   DD_BALANCE_TRAILING = 2  // measured from peak balance
};

//--- signal direction
enum ENUM_SIGNAL_DIR
{
   SIG_NONE = 0,
   SIG_BUY = 1,
   SIG_SELL = -1
};

//--- signal result (POD, no strings)
struct SSignalData
{
   int      direction;    // 0 none, 1 buy, -1 sell
   double   score;        // confluence score
};

//--- persisted state (POD only - used with FileWriteStruct/FileReadStruct)
struct SStateData
{
   long     magic;
   int      eaState;
   int      cycle;
   int      wins;
   int      losses;
   int      totalBaskets;
   int      consecutiveLosses;
   int      cyclesToday;
   int      lastDay;
   int      progMode;
   double   initialBalance;   // deposit baseline - NEVER re-seeded from equity
   double   peakEquity;       // seeded from initialBalance, only goes UP
   double   peakBalance;
   double   dayStartBalance;
   double   lastBasketPL;
   double   cumPL;
   uchar    firmName[32];
   uchar    pad[8];
};

//+------------------------------------------------------------------+
//| Day index for daily rollover detection                            |
//+------------------------------------------------------------------+
int HudiDayIndex(const datetime t)
{
   MqlDateTime d;
   TimeToStruct(t, d);
   return d.year * 1000 + d.day_of_year;
}

//+------------------------------------------------------------------+
//| State name helper                                                 |
//+------------------------------------------------------------------+
string HudiStateName(const int s)
{
   switch(s)
   {
      case STATE_WAIT_FOR_SIGNAL:   return "WAIT_FOR_SIGNAL";
      case STATE_CHECK_CONDITIONS:  return "CHECK_CONDITIONS";
      case STATE_CHECK_RISK:        return "CHECK_RISK";
      case STATE_OPENING_BASKET:    return "OPENING_BASKET";
      case STATE_VERIFY_BASKET:     return "VERIFY_BASKET";
      case STATE_MANAGING_BASKET:   return "MANAGING_BASKET";
      case STATE_CLOSING_BASKET:    return "CLOSING_BASKET";
      case STATE_VERIFYING_CLOSURE: return "VERIFYING_CLOSURE";
      case STATE_UPDATE_CYCLE:      return "UPDATE_CYCLE";
      case STATE_COOLDOWN:          return "COOLDOWN";
      case STATE_EMERGENCY_STOP:    return "EMERGENCY_STOP";
   }
   return "UNKNOWN";
}

#endif // __HUDI_V3_TYPES_MQH__
