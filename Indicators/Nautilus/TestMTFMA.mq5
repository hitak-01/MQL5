//+------------------------------------------------------------------+
//|                                              TestMTFMA.mq5       |
//|                                  Copyright 2026, Antigravity AI  |
//|                  Multi-Timeframe MA Test for Backfill Validation |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.01"
#property indicator_chart_window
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

public:
   MTFMAActor(int period) : Actor("MTF_MA")
   {
      m_sma_m1  = new CSMARealtime(period);
      m_sma_m5  = new CSMARealtime(period);
      m_sma_m15 = new CSMARealtime(period);
   }
   
   ~MTFMAActor()
   {
      if(CheckPointer(m_sma_m1) == POINTER_DYNAMIC) delete m_sma_m1;
      if(CheckPointer(m_sma_m5) == POINTER_DYNAMIC) delete m_sma_m5;
      if(CheckPointer(m_sma_m15) == POINTER_DYNAMIC) delete m_sma_m15;
   }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, PERIOD_M1);
      subscribe_bars(_Symbol, PERIOD_M5);
      subscribe_bars(_Symbol, PERIOD_M15);
      
      BarType bt_m1(_Symbol, PERIOD_M1);
      BarType bt_m5(_Symbol, PERIOD_M5);
      BarType bt_m15(_Symbol, PERIOD_M15);
      
      register_indicator_for_bars(bt_m1, m_sma_m1);
      register_indicator_for_bars(bt_m5, m_sma_m5);
      register_indicator_for_bars(bt_m15, m_sma_m15);
      
      // Request backfill
      request_bars(bt_m1, 200);
      request_bars(bt_m5, 200);
      request_bars(bt_m15, 200);
      
      Print("[MTFMA] Started");
   }

   virtual void on_tick(const MqlTick &tick) override
   {
      // Update the current bar (preview)
      if(m_sma_m1.initialized()) BufferMA_M1[0] = m_sma_m1.realtime_value();
      
      if(m_sma_m5.initialized()) {
         double rv = m_sma_m5.realtime_value();
         _fill_realtime_window(BufferMA_M5, rv, PERIOD_M5);
      }
      
      if(m_sma_m15.initialized()) {
         double rv = m_sma_m15.realtime_value();
         _fill_realtime_window(BufferMA_M15, rv, PERIOD_M15);
      }
   }

   virtual void on_bar(const Bar &bar) override { _process_bar(bar, false); }
   virtual void on_historical_data(const Bar &bar) override { _process_bar(bar, true); }

private:
   void _process_bar(const Bar &bar, bool historical)
   {
      ENUM_TIMEFRAMES tf = _get_bar_tf(bar);
      datetime bar_time = (datetime)(bar.ts_event / 1000000000LL);
      int chart_idx = iBarShift(_Symbol, _Period, bar_time, false);
      if(chart_idx < 0) return;

      if(tf == PERIOD_M1) {
         if(m_sma_m1.initialized()) BufferMA_M1[chart_idx] = m_sma_m1.value();
      }
      else if(tf == PERIOD_M5) {
         if(m_sma_m5.initialized()) {
            double val = m_sma_m5.value();
            _fill_confirmed_window(BufferMA_M5, val, chart_idx, PERIOD_M5);
         }
      }
      else if(tf == PERIOD_M15) {
         if(m_sma_m15.initialized()) {
            double val = m_sma_m15.value();
            _fill_confirmed_window(BufferMA_M15, val, chart_idx, PERIOD_M15);
         }
      }
   }

   ENUM_TIMEFRAMES _get_bar_tf(const Bar &bar) {
      int tf_val = bar.bar_type.timeframe;
      return (ENUM_TIMEFRAMES)tf_val;
   }

   /**
    * Fills confirmed bars for MTF.
    * For a 15m bar at chart_idx (e.g. index 15 on M1 chart), 
    * it fills index 15, 14, 13... up to 0 or the next bar.
    */
   void _fill_confirmed_window(double &buffer[], double val, int start_idx, ENUM_TIMEFRAMES tf) {
      if(_Period >= tf) {
         if(start_idx < ArraySize(buffer)) buffer[start_idx] = val;
         return;
      }
      
      int bars_in_tf = (int)(PeriodSeconds(tf) / PeriodSeconds(_Period));
      for(int i = 0; i < bars_in_tf; i++) {
         int idx = start_idx - i;
         if(idx >= 1 && idx < ArraySize(buffer)) {
            buffer[idx] = val;
         }
      }
   }

   /**
    * Fills current incomplete higher TF bar on chart.
    */
   void _fill_realtime_window(double &buffer[], double val, ENUM_TIMEFRAMES tf) {
      if(_Period >= tf) {
         buffer[0] = val;
         return;
      }
      
      // Calculate how many M1 bars into the current 5m/15m bar we are
      datetime now = TimeCurrent();
      datetime bar_start = (datetime)((long)now / PeriodSeconds(tf) * PeriodSeconds(tf));
      int bars_since_start = (int)((now - bar_start) / PeriodSeconds(_Period)) + 1;
      
      for(int i = 0; i < bars_since_start && i < ArraySize(buffer); i++) {
         buffer[i] = val;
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
   
   // Crucial: Use 0.0 as empty value for drawing control
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0.0);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, 0.0);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, 0.0);
   
   ArrayInitialize(BufferMA_M1, 0.0);
   ArrayInitialize(BufferMA_M5, 0.0);
   ArrayInitialize(BufferMA_M15, 0.0);
   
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
