//+------------------------------------------------------------------+
//|                                              TestMTFMA.mq5       |
//|                                  Copyright 2026, Antigravity AI  |
//|                  Multi-Timeframe MA Test for Backfill Validation |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_separate_window
#property indicator_buffers 3
#property indicator_plots   3

#property indicator_label1  "MA M1"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrYellow
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#property indicator_label2  "MA M5"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrCyan
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2

#property indicator_label3  "MA M15"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrMagenta
#property indicator_style3  STYLE_SOLID
#property indicator_width3  2

input int MA_PERIOD = 14;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/SMARealtime.mqh>

// Buffers
double BufferMA_M1[];
double BufferMA_M5[];
double BufferMA_M15[];

// Global objects
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

//+------------------------------------------------------------------+
//| MTF MA Actor - Observes multiple timeframes simultaneously       |
//+------------------------------------------------------------------+
class MTFMAActor : public Actor
{
private:
   CSMARealtime *m_sma_m1;
   CSMARealtime *m_sma_m5;
   CSMARealtime *m_sma_m15;
   
   int m_bar_count_m1;
   int m_bar_count_m5;
   int m_bar_count_m15;

public:
   MTFMAActor(int period) : Actor("MTF_MA")
   {
      m_sma_m1  = new CSMARealtime(period);
      m_sma_m5  = new CSMARealtime(period);
      m_sma_m15 = new CSMARealtime(period);
      
      m_bar_count_m1 = 0;
      m_bar_count_m5 = 0;
      m_bar_count_m15 = 0;
   }
   
   ~MTFMAActor()
   {
      if(CheckPointer(m_sma_m1) == POINTER_DYNAMIC) delete m_sma_m1;
      if(CheckPointer(m_sma_m5) == POINTER_DYNAMIC) delete m_sma_m5;
      if(CheckPointer(m_sma_m15) == POINTER_DYNAMIC) delete m_sma_m15;
   }
   
   virtual void on_start() override
   {
      // Subscribe to multiple timeframes
      subscribe_bars(_Symbol, PERIOD_M1);
      subscribe_bars(_Symbol, PERIOD_M5);
      subscribe_bars(_Symbol, PERIOD_M15);
      
      // Register indicators for each timeframe
      BarType bt_m1(_Symbol, PERIOD_M1);
      BarType bt_m5(_Symbol, PERIOD_M5);
      BarType bt_m15(_Symbol, PERIOD_M15);
      
      register_indicator_for_bars(bt_m1, m_sma_m1);
      register_indicator_for_bars(bt_m5, m_sma_m5);
      register_indicator_for_bars(bt_m15, m_sma_m15);
      
      // Request initial backfill (increased count for stability)
      request_bars(bt_m1, 200);
      request_bars(bt_m5, 200);
      request_bars(bt_m15, 200);
      
      Print("[MTFMA] Started - monitoring M1, M5, M15");
   }

   virtual void on_tick(const MqlTick &tick) override
   {
      // Update Bar[0] with latest preview (Real-time update)
      if(m_sma_m1.initialized()) BufferMA_M1[0] = m_sma_m1.realtime_value();
      
      // Higher TF previews on Bar[0]
      if(m_sma_m5.initialized()) BufferMA_M5[0] = m_sma_m5.realtime_value();
      if(m_sma_m15.initialized()) BufferMA_M15[0] = m_sma_m15.realtime_value();
   }

   virtual void on_bar(const Bar &bar) override
   {
      _process_bar(bar, false);
   }
   
   virtual void on_historical_data(const Bar &bar) override
   {
      _process_bar(bar, true);
   }

private:
   ENUM_TIMEFRAMES _parse_timeframe(const string &spec)
   {
      if(spec == "PERIOD_M1" || spec == "1") return PERIOD_M1;
      if(spec == "PERIOD_M5" || spec == "5") return PERIOD_M5;
      if(spec == "PERIOD_M15" || spec == "15") return PERIOD_M15;
      if(spec == "PERIOD_M30" || spec == "30") return PERIOD_M30;
      if(spec == "PERIOD_H1" || spec == "16385") return PERIOD_H1;
      
      if(StringFind(spec, "M15") >= 0) return PERIOD_M15;
      if(StringFind(spec, "M5") >= 0) return PERIOD_M5;
      if(StringFind(spec, "M1") >= 0) return PERIOD_M1;
      
      return PERIOD_CURRENT;
   }

   void _process_bar(const Bar &bar, bool historical)
   {
      string spec = bar.bar_type.spec.spec;
      ENUM_TIMEFRAMES tf = _parse_timeframe(spec);
      datetime bar_time = (datetime)(bar.ts_event / 1000000000LL);
      
      // Map to chart index based on CURRENT CHART timeframe
      int chart_idx = iBarShift(_Symbol, _Period, bar_time, false);
      if(chart_idx < 0) return;

      double val = 0;
      if(tf == PERIOD_M1)
      {
         m_bar_count_m1++;
         if(m_sma_m1.initialized()) {
            val = m_sma_m1.value();
            if(chart_idx < ArraySize(BufferMA_M1)) BufferMA_M1[chart_idx] = val;
         }
      }
      else if(tf == PERIOD_M5)
      {
         m_bar_count_m5++;
         if(m_sma_m5.initialized())
         {
            val = m_sma_m5.value();
            if(chart_idx < ArraySize(BufferMA_M5)) {
               BufferMA_M5[chart_idx] = val;
               _fill_buffer_gap(BufferMA_M5, chart_idx, tf);
            }
         }
      }
      else if(tf == PERIOD_M15)
      {
         m_bar_count_m15++;
         if(m_sma_m15.initialized())
         {
            val = m_sma_m15.value();
            if(chart_idx < ArraySize(BufferMA_M15)) {
               BufferMA_M15[chart_idx] = val;
               _fill_buffer_gap(BufferMA_M15, chart_idx, tf);
            }
         }
      }

      // Logging for diagnostic
      if(!historical || (tf == PERIOD_M15 && m_bar_count_m15 < 10) || m_bar_count_m1 % 100 == 0)
      {
         PrintFormat("[MTFMA] %s | BarTime:%s | ChartIdx:%d | Val:%.5f | %s", 
                     EnumToString(tf), TimeToString(bar_time), chart_idx, val,
                     historical ? "HIST" : "LIVE");
      }
   }

   /**
    * Fills the buffer backwards from start_idx to the next bar on the chart 
    * to avoid gaps in MTF display.
    */
   void _fill_buffer_gap(double &buffer[], int start_idx, ENUM_TIMEFRAMES tf)
   {
      if(_Period >= tf) return; // Chart is higher TF than indicator, no gap filler needed
      
      int bars_to_fill = (int)(PeriodSeconds(tf) / PeriodSeconds(_Period));
      for(int i = 1; i < bars_to_fill; i++)
      {
         int fill_idx = start_idx - i;
         if(fill_idx >= 0 && fill_idx < ArraySize(buffer))
         {
            // Only fill if it's currently EMPTY_VALUE to avoid overwriting existing data
            if(buffer[fill_idx] == EMPTY_VALUE || buffer[fill_idx] == 0)
               buffer[fill_idx] = buffer[start_idx];
         }
      }
   }
};

MTFMAActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, BufferMA_M1, INDICATOR_DATA);
   SetIndexBuffer(1, BufferMA_M5, INDICATOR_DATA);
   SetIndexBuffer(2, BufferMA_M15, INDICATOR_DATA);
   
   ArraySetAsSeries(BufferMA_M1, true);
   ArraySetAsSeries(BufferMA_M5, true);
   ArraySetAsSeries(BufferMA_M15, true);
   
   ArrayInitialize(BufferMA_M1, EMPTY_VALUE);
   ArrayInitialize(BufferMA_M5, EMPTY_VALUE);
   ArrayInitialize(BufferMA_M15, EMPTY_VALUE);
   
   g_trader = new Trader();
   g_trader.add_bar_type(PERIOD_M1);
   g_trader.add_bar_type(PERIOD_M5);
   g_trader.add_bar_type(PERIOD_M15);
   
   g_data_client = new DataClient();
   g_actor = new MTFMAActor(MA_PERIOD);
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
