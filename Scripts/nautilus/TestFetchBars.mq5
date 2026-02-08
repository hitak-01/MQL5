//+------------------------------------------------------------------+
//|                                              TestFetchBars.mq5   |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property script_show_inputs

#include <Nautilus/DataClient.mqh>

//+------------------------------------------------------------------+
//| Script program start function                                    |
//+------------------------------------------------------------------+
void OnStart()
{
   DataClient data_client;
   CArrayObj bars;
   
   // 1. Prepare BarType and Time Range
   
   BarType bt(_Symbol, _Period);
   datetime end = TimeCurrent();
   datetime start = end - (PeriodSeconds(_Period) * 10); // Last 10 bars
   
   PrintFormat("--- Testing fetch_bars for %s (%s) ---", bt.symbol, EnumToString((ENUM_TIMEFRAMES)bt.timeframe));
   PrintFormat("Range: %s to %s", TimeToString(start), TimeToString(end));

   // 2. Call synchronous fetch
   int count = data_client.fetch_bars(bt, start, end, bars);
   
   // 3. Verify results
   if(count > 0)
   {
      PrintFormat("Success: Fetched %d bars.", count);
      for(int i = 0; i < bars.Total(); i++)
      {
         CBar *b_obj = (CBar*)bars.At(i);
         if(CheckPointer(b_obj) != POINTER_INVALID)
         {
            Bar b = b_obj.data;
            datetime b_time = (datetime)(b.ts_event / 1000000000LL);
            PrintFormat("Bar [%d]: Time=%s, O=%.5f, C=%.5f, V=%.0f", 
                        i, TimeToString(b_time), b.open, b.close, b.volume);
         }
      }
   }
   else
   {
      Print("Error: Failed to fetch bars or no data in range.");
   }
   
   Print("--- Test Completed ---");
}
//+------------------------------------------------------------------+
