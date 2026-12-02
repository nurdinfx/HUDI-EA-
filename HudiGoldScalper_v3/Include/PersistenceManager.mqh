//+------------------------------------------------------------------+
//| PersistenceManager.mqh - saves/restores EA state (FILE_COMMON)    |
//+------------------------------------------------------------------+
#ifndef __HUDI_V3_PERSISTENCE_MQH__
#define __HUDI_V3_PERSISTENCE_MQH__

#include "Types.mqh"
#include "Logger.mqh"

class CPersistenceManager
{
private:
   string m_fileName;

public:
   void Init(const long magic)
   {
      m_fileName = "HudiV3_State_" + IntegerToString(magic) + ".bin";
      HudiLogInfo("Persistence initialized: " + m_fileName + " (FILE_COMMON)");
   }

   string FileName() const { return m_fileName; }

   //+---------------------------------------------------------------+
   //| Save full state struct                                         |
   //+---------------------------------------------------------------+
   bool Save(SStateData &data)
   {
      int h = FileOpen(m_fileName, FILE_BIN | FILE_WRITE | FILE_COMMON);
      if(h == INVALID_HANDLE)
      {
         HudiLogError("Save failed, FileOpen error " + IntegerToString(GetLastError()));
         return false;
      }
      uint written = FileWriteStruct(h, data);
      FileClose(h);
      if(written == 0)
      {
         HudiLogError("Save failed, FileWriteStruct wrote 0 bytes");
         return false;
      }
      HudiLogDebug("State saved (" + IntegerToString((int)written) + " bytes)");
      return true;
   }

   //+---------------------------------------------------------------+
   //| Load state struct, false if no file / empty                   |
   //+---------------------------------------------------------------+
   bool Load(SStateData &data)
   {
      if(!FileIsExist(m_fileName, FILE_COMMON))
      {
         HudiLogInfo("No saved state found - fresh start");
         return false;
      }
      int h = FileOpen(m_fileName, FILE_BIN | FILE_READ | FILE_COMMON);
      if(h == INVALID_HANDLE)
      {
         HudiLogError("Load failed, FileOpen error " + IntegerToString(GetLastError()));
         return false;
      }
      uint read = FileReadStruct(h, data);
      FileClose(h);
      if(read == 0)
      {
         HudiLogError("Load failed, FileReadStruct read 0 bytes");
         return false;
      }
      HudiLogInfo("State restored (" + IntegerToString((int)read) + " bytes)");
      return true;
   }

   void Delete()
   {
      if(FileIsExist(m_fileName, FILE_COMMON))
         FileDelete(m_fileName, FILE_COMMON);
   }
};

#endif // __HUDI_V3_PERSISTENCE_MQH__
