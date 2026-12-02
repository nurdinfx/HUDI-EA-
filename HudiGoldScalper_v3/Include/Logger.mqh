//+------------------------------------------------------------------+
//| Logger.mqh - simple leveled logger                               |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_LOGGER_MQH__
#define __HUDI_V3_LOGGER_MQH__

#include "Types.mqh"

bool LoggerVerbose = false;   // set by main EA from input

void HudiLogInfo(const string msg)
{
   Print("[HUDI-V3][INFO] ", msg);
}

void HudiLogWarn(const string msg)
{
   Print("[HUDI-V3][WARN] ", msg);
}

void HudiLogError(const string msg)
{
   Print("[HUDI-V3][ERROR] ", msg);
}

void HudiLogDebug(const string msg)
{
   if(LoggerVerbose)
      Print("[HUDI-V3][DEBUG] ", msg);
}

#endif // __HUDI_V3_LOGGER_MQH__
