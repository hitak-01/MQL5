//+------------------------------------------------------------------+
//|                                   ExportRCISignalIndicator.mq5   |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property strict
#property indicator_chart_window

#include <Nautilus/SignalRunner.mqh>
#include <Nautilus/signals/RCISignal.mqh>

// --- Input Parameters ---
input int    InpRCIPeriod = 14;              // RCI Period
input int    InpHistory   = 1000;            // Number of history bars to export
input string InpFileName  = "rci_signals_indicator.csv"; // CSV Filename
input bool   InpRunOnLoad = true;            // Run export immediately on load

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpRunOnLoad)
   {
      Print("--- Starting RCI Signal Export (Indicator Mode) ---");
      
      // 1. Create the signal logic
      CRCISignal signal_logic(InpRCIPeriod);
      
      // 2. Use the encapsulated Task class to handle the "one-time flow"
      CSignalCsvExporterTask exporter(&signal_logic, InpFileName, true);
      
      // 3. Execute the historical pass (Script-like behavior)
      BarType bt(_Symbol, _Period);
      int processed = exporter.Run(bt, InpHistory, InpRCIPeriod + 100);
      
      PrintFormat("Export completed via CSignalHistoryRunner. Records: %d", processed);
   }
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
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
   // For a pure exporter indicator, we don't necessarily need real-time updates here,
   // unless the user wants to append new signals to the CSV.
   return(rates_total);
}
//+------------------------------------------------------------------+
