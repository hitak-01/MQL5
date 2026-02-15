//+------------------------------------------------------------------+
//|                                           TestStatusPainter.mq5  |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_separate_window
#property indicator_minimum 0
#property indicator_maximum 1
#property indicator_label1  "Status"

#include <MQLBasic\Visualization\StatusPainter.mqh>

//--- input parameters
input int      InpMaxSlots = 5;        // Maximum vertical slots
input string   InpPrefix   = "TEST-SIG"; // Object prefix

//--- global variables
CStatusPainter *g_painter = NULL;

//+------------------------------------------------------------------+
//| Custom Indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   // Create painter instance. 
   // -1 as the third argument enables "Auto-Latest Window" mode.
   g_painter = new CStatusPainter(InpPrefix, InpMaxSlots, -1, true);
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom Indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Destructor of CStatusPainter handles cleanup
   if(g_painter != NULL)
   {
      delete g_painter;
      g_painter = NULL;
   }
}

//+------------------------------------------------------------------+
//| Custom Indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   // Only draw on first run or new bar for this test
   int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
   
   for(int i = start; i < rates_total; i++)
   {
      // Draw a pattern for demonstration
      // Slot 0: Always Green
      g_painter.Draw(0, time[i], clrGreen);
      
      // Slot 1: Alternating Red/Blue
      g_painter.Draw(1, time[i], (i % 2 == 0) ? clrRed : clrBlue);
      
      // Slot 2: Only on every 5th bar
      if(i % 5 == 0)
         g_painter.Draw(2, time[i], clrYellow);
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
