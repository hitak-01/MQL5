//+------------------------------------------------------------------+
//|                                              TestSMARealtime.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1

#property indicator_label1  "SMA Realtime"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrYellow
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

input int PERIOD_VAL = 14;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/SMARealtime.mqh>

// Global variables
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;
double       ExtMABuffer[];

// --- SMA Actor ---
class MARealtimeActor : public Actor
{
private:
   CSMARealtime  *m_sma;

public:
   MARealtimeActor(int p) : Actor("MARealtime")
   {
      m_sma = new CSMARealtime(p);
   }
   
   ~MARealtimeActor() { if(CheckPointer(m_sma) == POINTER_DYNAMIC) delete m_sma; }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      subscribe_ticks(_Symbol);
      
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_sma);
      register_indicator_for_quote_ticks(_Symbol, m_sma);
       
      request_bars(bt, 500); 
   }

   virtual void on_tick(const MqlTick &tick) override { _draw_live(); }
   virtual void on_bar(const Bar &bar) override { _draw_historical(bar); }
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override { _draw_historical(bar); }

private:
   void _draw_historical(const Bar &bar)
   {
      if (m_sma.initialized())
      {
         // Convert nanoseconds (1e9) to seconds
         datetime time_sec = (datetime)(bar.ts_event / 1000000000LL);
         int idx = iBarShift(_Symbol, _Period, time_sec, false);
         
         if(idx >= 0 && idx < ArraySize(ExtMABuffer)) {
            ExtMABuffer[idx] = m_sma.value();
            // Explicit [TSET] label
            PrintFormat("[TSET] SMA Confirmed at idx %d, Time %s, Val %f", idx, TimeToString(time_sec), m_sma.value());
         }
      }
   }
   
   void _draw_live()
   {
      if (m_sma.initialized())
      {
         ExtMABuffer[0] = m_sma.value(); 
      }
   }
};

MARealtimeActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, ExtMABuffer, INDICATOR_DATA);
   ArraySetAsSeries(ExtMABuffer, true);
   ArrayInitialize(ExtMABuffer, EMPTY_VALUE);
   
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   
   g_actor = new MARealtimeActor(PERIOD_VAL); 
   g_trader.add_actor(g_actor); 
   
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(g_trader != NULL) { delete g_trader; g_trader = NULL; }
   if(g_data_client != NULL) { delete g_data_client; g_data_client = NULL; }
   MessageBus::ReleaseInstance();
}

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
