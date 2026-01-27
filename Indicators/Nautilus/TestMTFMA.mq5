//+------------------------------------------------------------------+
//|                                              TestMTFMA.mq5      |
//|                                  Copyright 2026, Antigravity AI  |
//|                  Multi-Timeframe MA Test for Backfill Validation |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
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
      
      // Request initial backfill
      request_bars(bt_m1, 100);
      request_bars(bt_m5, 100);
      request_bars(bt_m15, 100);
      
      Print("[MTFMA] Started - monitoring M1, M5, M15");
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
   void _process_bar(const Bar &bar, bool historical)
   {
      string tf = bar.bar_type.spec.spec;
      datetime bar_time = (datetime)(bar.ts_event / 1000000000LL);
      
      if(StringFind(tf, "PERIOD_M1") >= 0 || tf == "1")
      {
         m_bar_count_m1++;
         if(m_sma_m1.initialized())
         {
            int idx = iBarShift(_Symbol, PERIOD_M1, bar_time, false);
            if(idx >= 0 && idx < ArraySize(BufferMA_M1))
               BufferMA_M1[idx] = m_sma_m1.value();
         }
         PrintFormat("[MTFMA] M1 Bar #%d | Time: %s | SMA: %.5f | %s", 
                     m_bar_count_m1, TimeToString(bar_time), 
                     m_sma_m1.initialized() ? m_sma_m1.value() : 0.0,
                     historical ? "HIST" : "LIVE");
      }
      else if(StringFind(tf, "PERIOD_M5") >= 0 || tf == "5")
      {
         m_bar_count_m5++;
         if(m_sma_m5.initialized())
         {
            int idx = iBarShift(_Symbol, PERIOD_M5, bar_time, false);
            if(idx >= 0 && idx < ArraySize(BufferMA_M5))
               BufferMA_M5[idx] = m_sma_m5.value();
         }
         PrintFormat("[MTFMA] M5 Bar #%d | Time: %s | SMA: %.5f | %s", 
                     m_bar_count_m5, TimeToString(bar_time),
                     m_sma_m5.initialized() ? m_sma_m5.value() : 0.0,
                     historical ? "HIST" : "LIVE");
      }
      else if(StringFind(tf, "PERIOD_M15") >= 0 || tf == "15")
      {
         m_bar_count_m15++;
         if(m_sma_m15.initialized())
         {
            int idx = iBarShift(_Symbol, PERIOD_M15, bar_time, false);
            if(idx >= 0 && idx < ArraySize(BufferMA_M15))
               BufferMA_M15[idx] = m_sma_m15.value();
         }
         PrintFormat("[MTFMA] M15 Bar #%d | Time: %s | SMA: %.5f | %s", 
                     m_bar_count_m15, TimeToString(bar_time),
                     m_sma_m15.initialized() ? m_sma_m15.value() : 0.0,
                     historical ? "HIST" : "LIVE");
      }
   }
};

MTFMAActor *g_actor = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                          |
//+------------------------------------------------------------------+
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
   
   // Create Trader with MTF support
   g_trader = new Trader();
   g_trader.add_bar_type(PERIOD_M1);
   g_trader.add_bar_type(PERIOD_M5);
   g_trader.add_bar_type(PERIOD_M15);
   
   g_data_client = new DataClient();
   
   g_actor = new MTFMAActor(MA_PERIOD);
   g_trader.add_actor(g_actor);
   
   Print("[MTFMA] Indicator initialized");
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                        |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_trader != NULL) { delete g_trader; g_trader = NULL; }
   if(g_data_client != NULL) { delete g_data_client; g_data_client = NULL; }
   MessageBus::ReleaseInstance();
   Print("[MTFMA] Indicator deinitialized");
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                               |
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
   if(!s_started) 
   { 
      g_trader.start(); 
      s_started = true; 
   }
   
   g_trader.handle_tick();
   
   return(rates_total);
}
