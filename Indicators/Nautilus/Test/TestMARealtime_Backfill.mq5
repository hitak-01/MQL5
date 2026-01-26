//+------------------------------------------------------------------+
//|                                  TestMARealtime_Backfill.mq5     |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.01"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

#property indicator_label1  "SMA M1 Realtime"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrYellow
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#property indicator_label2  "SMA M5 Realtime"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrCyan
#property indicator_style2  STYLE_SOLID
#property indicator_width2  1

double ExtMABufferM1[];
double ExtMABufferM5[];

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/SMARealtime.mqh>

input int PERIOD_VAL = 14;
input ENUM_TIMEFRAMES TF_HIGH = PERIOD_M5;
input int INITIAL_OFFSET_M5 = 3600; 
input int INTERMITTENT_GAP_INTERVAL = 50; 
input int INTERMITTENT_GAP_DURATION = 10; 

Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

class MARealtimeBackfillActor : public Actor
{
private:
   int            m_period;
   CSMARealtime  *m_sma_m1;
   CSMARealtime  *m_sma_m5;

public:
   MARealtimeBackfillActor(int period) 
      : Actor("MARealtime_Backfill", _Period), m_period(period)
   {
      m_sma_m1 = new CSMARealtime(m_period);
      m_sma_m5 = new CSMARealtime(m_period);
   }
   
   ~MARealtimeBackfillActor()
   {
      if(CheckPointer(m_sma_m1) == POINTER_DYNAMIC) delete m_sma_m1;
      if(CheckPointer(m_sma_m5) == POINTER_DYNAMIC) delete m_sma_m5;
   }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      subscribe_bars(_Symbol, TF_HIGH); 
      subscribe_ticks(_Symbol);
            
      BarType bt_m1(_Symbol, _Period);
      register_indicator_for_bars(bt_m1, m_sma_m1);
      
      BarType bt_m5(_Symbol, TF_HIGH);
      register_indicator_for_bars(bt_m5, m_sma_m5);
      
      register_indicator_for_quote_ticks(_Symbol, m_sma_m1);
      register_indicator_for_quote_ticks(_Symbol, m_sma_m5);
      
      request_bars(bt_m1, 100);
      request_bars(bt_m5, 100);
   }

   virtual void on_tick(const MqlTick &tick) override { _draw_live(); }
   virtual void on_bar(const Bar &bar) override { _draw_historical(bar); }
   virtual void on_historical_data(const Bar &bar) override { _draw_historical(bar); }

private:
   void _draw_historical(const Bar &bar)
   {
      // Standard TSET conversion: nanos / 10^9
      datetime time_sec = (datetime)(bar.ts_event / 1000000000LL);
      if(bar.bar_type.timeframe == (int)TF_HIGH)
      {
         if (m_sma_m5.initialized())
         {
            int idx = iBarShift(_Symbol, TF_HIGH, time_sec, false);
            if(idx >= 0 && idx < ArraySize(ExtMABufferM5))
               ExtMABufferM5[idx] = m_sma_m5.value();
         }
      }
      else if(bar.bar_type.timeframe == (int)_Period)
      {
         if (m_sma_m1.initialized())
         {
            int idx = iBarShift(_Symbol, _Period, time_sec, false);
            if(idx >= 0 && idx < ArraySize(ExtMABufferM1)) {
               ExtMABufferM1[idx] = m_sma_m1.value();
               // Explicit [TSET] label
               PrintFormat("[TSET] MA confirmed at idx %d, Time %s, Val %f", idx, TimeToString(time_sec), m_sma_m1.value());
            }
         }
      }
   }
   
   void _draw_live()
   {
      if(m_sma_m1.initialized()) ExtMABufferM1[0] = m_sma_m1.value();
      if(m_sma_m5.initialized()) ExtMABufferM5[0] = m_sma_m5.value();
   }
};

MARealtimeBackfillActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, ExtMABufferM1, INDICATOR_DATA);
   ArraySetAsSeries(ExtMABufferM1, true);
   
   SetIndexBuffer(1, ExtMABufferM5, INDICATOR_DATA);
   ArraySetAsSeries(ExtMABufferM5, true);
   
   g_trader = new Trader();
   if(INITIAL_OFFSET_M5 > 0) g_trader.set_simulation_offset(TF_HIGH, INITIAL_OFFSET_M5);
   
   g_data_client = new DataClient(); 
   g_actor = new MARealtimeBackfillActor(PERIOD_VAL); 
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
   
   static int tick_counter = 0;
   static int gap_counter = 0;
   tick_counter++;
   
   if(gap_counter > 0) {
      gap_counter--;
      if(gap_counter == 0) Print("Connection Restored (Simulated)");
      return(rates_total);
   }
   
   if(INTERMITTENT_GAP_INTERVAL > 0 && tick_counter % INTERMITTENT_GAP_INTERVAL == 0) {
      PrintFormat("Connection Lost (Simulated). skipping %d ticks.", INTERMITTENT_GAP_DURATION);
      gap_counter = INTERMITTENT_GAP_DURATION;
      return(rates_total);
   }
   
   g_trader.handle_tick();
   return(rates_total);
}
