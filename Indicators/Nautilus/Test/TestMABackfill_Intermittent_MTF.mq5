//+------------------------------------------------------------------+
//|                                TestMABackfill_Intermittent_MTF.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

#property indicator_label1  "SMA M1"
#property indicator_type1   DRAW_SECTION
#property indicator_color1  clrRed
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1

#property indicator_label2  "SMA M5"
#property indicator_type2   DRAW_SECTION
#property indicator_color2  clrBlue
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2

// Plot buffers
double ExtMABufferM1[];
double ExtMABufferM5[];

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/SMA.mqh>

Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;
ENUM_TIMEFRAMES g_tf_high = PERIOD_M5;

class MAActor : public Actor
{
private:
   int            m_period;
   CSMA           *m_sma_m1;
   CSMA           *m_sma_m5;

public:
   MAActor(int period) 
      : Actor("MAActor_Dual", PERIOD_CURRENT), m_period(period)
   {
      m_sma_m1 = new CSMA(m_period);
      m_sma_m5 = new CSMA(m_period);
   }
   
   ~MAActor()
   {
      if(CheckPointer(m_sma_m1) == POINTER_DYNAMIC) delete m_sma_m1;
      if(CheckPointer(m_sma_m5) == POINTER_DYNAMIC) delete m_sma_m5;
   }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, PERIOD_M1);
      subscribe_bars(_Symbol, g_tf_high); 
            
      BarType bt_m1(_Symbol, PERIOD_M1);
      register_indicator_for_bars(bt_m1, m_sma_m1);
      
      BarType bt_m5(_Symbol, g_tf_high);
      register_indicator_for_bars(bt_m5, m_sma_m5);
      
      int history_depth = 100;
      request_bars(BarType(_Symbol, PERIOD_M1), history_depth);
      request_bars(BarType(_Symbol, g_tf_high), history_depth);
   }

   virtual void on_bar(const Bar &bar) override
   {
      _draw(bar);
   }

   virtual void on_historical_data(const Bar &bar) override
   {
      _draw(bar);
   }

private:
   void _draw(const Bar &bar)
   {
      if(bar.bar_type.timeframe == (int)g_tf_high)
      {
         if (m_sma_m5.initialized())
         {
            double val = m_sma_m5.value();
            int idx = iBarShift(_Symbol, PERIOD_M1, (datetime)bar.ts_event, false);
            if(idx >= 0 && idx < ArraySize(ExtMABufferM5))
               ExtMABufferM5[idx] = val;
         }
      }
      else
      {
         if (m_sma_m1.initialized())
         {
            double val = m_sma_m1.value();
            int idx = iBarShift(_Symbol, PERIOD_M1, (datetime)bar.ts_event, false);
            if(idx >= 0 && idx < ArraySize(ExtMABufferM1))
               ExtMABufferM1[idx] = val;
         }
      }
   }
};

MAActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, ExtMABufferM1, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0.0);
   ArraySetAsSeries(ExtMABufferM1, true);
   
   SetIndexBuffer(1, ExtMABufferM5, INDICATOR_DATA);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, 0.0);
   ArraySetAsSeries(ExtMABufferM5, true);
   
   g_trader = new Trader();
   g_trader.add_bar_type(PERIOD_M1);
   g_trader.add_bar_type(g_tf_high);
   
   g_data_client = new DataClient(); 
   g_actor = new MAActor(14); 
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
   if(g_trader == NULL || g_actor == NULL) return 0;
   
   static bool s_started = false;
   if(!s_started)
   {
      g_trader.start();
      s_started = true;
   }
   
   g_trader.handle_tick();
   return(rates_total);
}
