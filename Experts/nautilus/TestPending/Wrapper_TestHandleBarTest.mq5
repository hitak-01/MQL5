//+------------------------------------------------------------------+
//|                               Wrapper_TestHandleBarTest.mq5      |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Test"
#property link      ""
#property version   "1.00"

int OnInit()
  {
   int handle = iCustom(Symbol(), Period(), "nautilus\\TestPending\\TestRCIRealtime_HandleBarTest");
   if(handle == INVALID_HANDLE)
     {
      Print("Wrapper: Failed to load indicator. Error: ", GetLastError());
      return(INIT_FAILED);
     }
   Print("Wrapper: Successfully loaded indicator.");
   return(INIT_SUCCEEDED);
  }
