//+------------------------------------------------------------------+
//|                                         NautilusRCI_Compare.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   1

//--- plot Nautilus RCI (Subwindow 1)
#property indicator_label1  "Nautilus RCI"
#property indicator_type1   DRAW_COLOR_LINE 
#property indicator_color1  clrAquamarine, clrPink
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

input int PERIOD_VAL = 14;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/RCIRealtime.mqh>

// --- Global variables ---
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

double       NautilusRCIBuffer[];
double       NautilusColorBuffer[];

// --- RCI Strategy (Nautilus Version) ---
class RCICompareStrategy : public Actor
{
private:
   CRCIRealtime  *m_rci;

public:
   RCICompareStrategy(int p) : Actor("RCICompare")
   {
      m_rci = new CRCIRealtime(p);
   }
   
   ~RCICompareStrategy() { if(CheckPointer(m_rci) == POINTER_DYNAMIC) delete m_rci; }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      subscribe_ticks(_Symbol);
      
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_rci);
      
      request_bars(bt, 200);
   }

   virtual void on_tick(const MqlTick &tick) override { 
      _draw_live(); 
   }
   virtual void on_bar(const Bar &bar) override { _draw_historical(bar); }
   virtual void on_historical_data(const Bar &bar) override { _draw_historical(bar); }

private:
   void _draw_historical(const Bar &bar)
   {
      if (m_rci.initialized())
      {
         datetime time_sec = (datetime)(bar.ts_event / 1000000000LL);
         int idx = iBarShift(_Symbol, _Period, time_sec, false);
         if(idx >= 0 && idx < ArraySize(NautilusRCIBuffer))
         {
            NautilusRCIBuffer[idx] = m_rci.confirmed_value();
            NautilusColorBuffer[idx] = m_rci.get_color_index();
         }
      }
   }
   
   void _draw_live()
   {
      if (m_rci.initialized())
      {
         NautilusRCIBuffer[0] = m_rci.value();
         NautilusColorBuffer[0] = (NautilusRCIBuffer[0] >= NautilusRCIBuffer[1]) ? 0 : 1;
      }
   }
};

RCICompareStrategy *g_actor = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, NautilusRCIBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, NautilusColorBuffer, INDICATOR_COLOR_INDEX);
   
   ArraySetAsSeries(NautilusRCIBuffer, true);
   ArraySetAsSeries(NautilusColorBuffer, true);
   
   IndicatorSetInteger(INDICATOR_LEVELS, 3);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 0, 80.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, -80.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 2, 0.0);
   
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   
   g_actor = new RCICompareStrategy(PERIOD_VAL); 
   g_trader.add_actor(g_actor); 
   
   // --- Add Native RCI via addindicator (Subwindow 2) ---
   int handle_nat = iCustom(_Symbol, _Period, "MQLBasic\\Color_RCI", PERIOD_VAL);
   if(handle_nat != INVALID_HANDLE)
   {
      // Try to add to window 2. If it doesn't exist, MT5 will create it or add sequentially.
      if(!ChartIndicatorAdd(0, 2, handle_nat))
      {
         // If window index 2 is not yet ready, use -1 to add a new window
         ChartIndicatorAdd(0, -1, handle_nat);
      }
   }
   else
   {
      Print("Failed to load MQLBasic\\Color_RCI. Please ensure it is compiled.");
   }
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_trader != NULL) { delete g_trader; g_trader = NULL; }
   if(g_data_client != NULL) { delete g_data_client; g_data_client = NULL; }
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
   
   static bool s_started = false;
   if(!s_started) { g_trader.start(); s_started = true; }
   g_trader.handle_tick();
   
   return(rates_total);
}
