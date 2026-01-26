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
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrRed
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1

#property indicator_label2  "SMA M5"
#property indicator_type2   DRAW_LINE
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

//--- Globals
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;
// Hardcoded Helper: Target Timeframe
ENUM_TIMEFRAMES g_tf_high = PERIOD_M5;

//+------------------------------------------------------------------+
//| MTF Moving Average Actor                                         |
//+------------------------------------------------------------------+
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
      // Subscribe BOTH
      subscribe_bars(_Symbol, PERIOD_M1); // Chart TF
      subscribe_bars(_Symbol, g_tf_high); // M5
            
      // Register Indicators
      BarType bt_m1(_Symbol, PERIOD_M1);
      register_indicator_for_bars(bt_m1, m_sma_m1);
      
      BarType bt_m5(_Symbol, g_tf_high);
      register_indicator_for_bars(bt_m5, m_sma_m5);
      
      // Request History for BOTH
      int history_depth = 100;
      request_bars(BarType(_Symbol, PERIOD_M1), history_depth);
      request_bars(BarType(_Symbol, g_tf_high), history_depth);
   }

   virtual void handle_bar(const Bar *bar, bool historical) override
   {
      // Dispatch based on Bar Timeframe
      if(bar.bar_type.timeframe == (int)g_tf_high)
      {
         // --- M5 Handling ---
         if (m_sma_m5.initialized())
         {
            double val = m_sma_m5.value();
            
            // Visual Update: Map M5 bar time to Chart (M1) index
            // M5 bars cover a range of M1 bars. We fill the bar range or just the start point.
            // Standard "Step" visual can be approximated by filling range if desired, 
            // but standard iBarShift logic usually targets the specific time point.
            // For rigorous MTF visualization, stepping is often preferred, but here we align to start time.
            
            int idx = iBarShift(_Symbol, PERIOD_M1, (datetime)bar.ts_event, true);
            if(idx >= 0 && idx < ArraySize(ExtMABufferM5))
            {
               // FILL LOGIC: Since M5 bar represents M5 period, we might want to fill 
               // the previous 5 M1 bars to create a "step" effect, OR just the anchor point.
               // Reference pattern (TestMABackfill_Intermittent) does simple assignment.
               // However, for MTF, simple assignment at `idx` leaves gaps.
               // Let's stick to the REFERENCE PATTERN: Simple Assignment.
               ExtMABufferM5[idx] = val;
               
                // OPTIONAL: Fill the gap to previous M5 bar (make it look stepped)
                // This logic is purely visual enhancement. If strict reference adherence is required,
                // we only map exact timestamps. Let's do exact mapping first.
            }
         }
      }
      else
      {
         // --- M1 Handling (Default) ---
         if (m_sma_m1.initialized())
         {
            double val = m_sma_m1.value();
            int idx = iBarShift(_Symbol, PERIOD_M1, (datetime)bar.ts_event, true);
            if(idx >= 0 && idx < ArraySize(ExtMABufferM1))
            {
               ExtMABufferM1[idx] = val;
            }
         }
      }
                  
      Actor::handle_bar(bar, historical);
   }
   
   virtual void on_bar(const Bar &bar) override {} 
};

MAActor *g_actor = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, ExtMABufferM1, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0.0);
   ArraySetAsSeries(ExtMABufferM1, true);
   
   SetIndexBuffer(1, ExtMABufferM5, INDICATOR_DATA);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, 0.0);
   ArraySetAsSeries(ExtMABufferM5, true);
   
   Print("--- Starting Dual-TF Intermittent Test (M1 & M5 SMA) ---");
   
   g_trader = new Trader();
   // Register both required Bar Types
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
   
   // Lazy Start
   static bool s_started = false;
   if(!s_started)
   {
      g_trader.start();
      s_started = true;
   }
   
   // Intermittent Simulation
   MqlDateTime dt;
   TimeCurrent(dt);
   static bool s_is_disconnected = false;
   bool should_disconnect = (dt.min >= 15 && dt.min < 20);
   
   if(should_disconnect)
   {
      if(!s_is_disconnected)
      {
         PrintFormat("[Test] !!! CONNECTION LOST !!! (%s)", TimeToString(TimeCurrent()));
         s_is_disconnected = true;
      }
      return rates_total;
   }
   else
   {
      if(s_is_disconnected)
      {
         PrintFormat("[Test] ... CONNECTION RESTORED ... (%s)", TimeToString(TimeCurrent()));
         s_is_disconnected = false;
      }
      g_trader.handle_tick();
   }

   return(rates_total);
}
