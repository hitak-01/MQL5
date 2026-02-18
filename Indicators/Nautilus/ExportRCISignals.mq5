//+------------------------------------------------------------------+
//|                                         ExportRCISignals.mq5    |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/signals/RCISignal.mqh>
#include <Nautilus/SignalCsvExporter.mqh>

// --- Input Parameters ---
input int    InpRCIPeriod = 14;              // RCI Period
input string InpFileName  = "rci_signals.csv"; // CSV Filename
input int    InpHistory   = 1000;            // Number of historical bars to export

// --- Global Variables ---
Trader             *g_trader      = NULL;
DataClient         *g_data_client = NULL;
CRCISignal         *g_signal      = NULL;
CSignalCsvExporter *g_exporter    = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   // Initialize Nautilus components
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   
   // Create the signal logic
   g_signal = new CRCISignal(InpRCIPeriod);
   
   // Create the exporter (it's an Actor)
   g_exporter = new CSignalCsvExporter(g_signal, InpFileName);
   
   // Register the exporter to the trader
   g_trader.add_actor(g_exporter);
   
   // Request historical data to populate the CSV
   BarType bt(_Symbol, _Period);
   g_exporter.request_bars(bt, InpHistory);
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Cleanup
   if(CheckPointer(g_trader) != POINTER_INVALID) delete g_trader;
   if(CheckPointer(g_data_client) != POINTER_INVALID) delete g_data_client;
   if(CheckPointer(g_signal) != POINTER_INVALID) delete g_signal;
   
   // Release MessageBus singleton
   MessageBus::ReleaseInstance();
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
   if(g_trader == NULL) return 0;
   
   // Ensure the trader is started
   static bool s_started = false;
   if(!s_started) 
   { 
      g_trader.start(); 
      s_started = true; 
   }
   
   // Pass tick processing to the trader
   g_trader.handle_tick();
   
   return(rates_total);
}
//+------------------------------------------------------------------+
