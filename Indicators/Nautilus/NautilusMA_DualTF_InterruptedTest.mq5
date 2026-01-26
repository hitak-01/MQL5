//+------------------------------------------------------------------+
//|                           NautilusMA_DualTF_InterruptedTest.mq5  |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

// Plot 1: Current Timeframe SMA
#property indicator_label1  "Base SMA"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  2

// Plot 2: Higher Timeframe SMA
#property indicator_label2  "Higher TF SMA"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrTomato
#property indicator_width2  2
#property indicator_style2  STYLE_DOT

#include "../Include/Nautilus/Trader.mqh"
#include "../Include/Nautilus/Indicators/SMA.mqh"
#include "../Include/Nautilus/DataClient.mqh"

// --- input parameters
input int InpPeriod = 20;             // SMA Period
input ENUM_TIMEFRAMES InpHigherTF = PERIOD_H1; // Higher Timeframe
input int InpWarmup = 100;            // Warmup bars

// --- Interruption Test Parameters
input int InpInterruptionInterval = 5;      // Ticks between interruptions (e.g., 5 = call every 5th tick)
input int InpInterruptionDuration = 3;      // Number of ticks to skip during interruption
input bool InpEnableInterruption = true;    // Enable/Disable interruption test

// --- indicator buffers
double BufferBaseSMA[];
double BufferHTFSMA[];

/**
 * CSMATFVisualizerActor
 * Calculates SMA for multiple timeframes and maps them to the appropriate MQL5 buffers.
 * Now uses a single Actor instance to manage everything (Nautilus Parity).
 */
class CSMATFVisualizerActor : public CActor
{
private:
   CSMA*             m_base_sma;
   CSMA*             m_htf_sma;
   ENUM_TIMEFRAMES   m_htf;

public:
   CSMATFVisualizerActor(int period, ENUM_TIMEFRAMES htf) : CActor("DualTFVisualizer", PERIOD_CURRENT)
   {
      m_htf = htf;
      
      // 1. Current TF SMA
      m_base_sma = new CSMA(period);
      subscribe_bars(_Symbol, _Period);
      BarType bt_base(_Symbol, _Period);
      register_indicator_for_bars(bt_base, m_base_sma);
      
      // 2. Higher TF SMA
      if(htf != _Period)
      {
         m_htf_sma = new CSMA(period);
         subscribe_bars(_Symbol, htf);
         BarType bt_htf(_Symbol, htf);
         register_indicator_for_bars(bt_htf, m_htf_sma);
      }
      else m_htf_sma = NULL;
   }
   
   ~CSMATFVisualizerActor() 
   { 
      if(CheckPointer(m_base_sma) == POINTER_DYNAMIC) delete m_base_sma;
      if(CheckPointer(m_htf_sma) == POINTER_DYNAMIC) delete m_htf_sma;
   }

   virtual void on_message(const Message &msg) override
   {
      // 1. Let parent route the bars to indicators automatically (Nautilus style!)
      CActor::on_message(msg);

      // 2. Map calculated values to MQL5 chart buffers
      if(StringFind(msg.topic, "data.bars.") == 0)
      {
         CBar* cb = (CBar*)msg.data;
         datetime bar_time = (datetime)cb.data.ts_event;
         
         // Use the new timeframe field for reliable identification
         bool is_htf = (cb.data.bar_type.timeframe == (int)m_htf && m_htf != _Period);
         
         double val = is_htf ? m_htf_sma.value() : m_base_sma.value();
         
         if(val == 0) return;

         // Mapping logic
         int start_idx = iBarShift(_Symbol, _Period, bar_time, false);
         if(start_idx < 0) return;
         
         // For HTF, we horizontalize the value across all base bars until the next one.
         // During backfill, filling back to 0 is okay as it will be overwritten by newer bars.
         int end_idx = is_htf ? 0 : start_idx; 
         
         for(int i = end_idx; i <= start_idx; i++)
         {
            if(i < 0 || i >= ArraySize(BufferBaseSMA)) continue;
            if(!is_htf) BufferBaseSMA[i] = val;
            else        BufferHTFSMA[i] = val;
         }
      }
   }
   
   virtual void on_start() override
   {
      Print("[Actor] on_start: Requesting bars...");
      BarType bt_base(_Symbol, _Period); 
      request_bars(bt_base, InpWarmup);
      
      if(m_htf != _Period)
      {
         BarType bt_htf(_Symbol, m_htf);
         request_bars(bt_htf, InpWarmup);
      }
   }
};

// --- Globals
Trader*     G_ENGINE = NULL;
DataClient* G_DATA_CLIENT = NULL;

// --- Interruption Test State
static int g_tick_counter = 0;
static int g_skip_counter = 0;
static bool g_is_interrupting = false;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   PrintFormat("[Indicator] OnInit for %s, HTF=%s", _Symbol, EnumToString(InpHigherTF));
   PrintFormat("[Interruption Test] Enabled=%s, Interval=%d, Duration=%d", 
               InpEnableInterruption ? "YES" : "NO", 
               InpInterruptionInterval, 
               InpInterruptionDuration);
   
   SetIndexBuffer(0, BufferBaseSMA, INDICATOR_DATA);
   SetIndexBuffer(1, BufferHTFSMA, INDICATOR_DATA);
   
   // --- Fix: Ensure buffers are addressed as series ([0] is newest)
   // to align with iBarShift and Nautilus logic.
   ArraySetAsSeries(BufferBaseSMA, true);
   ArraySetAsSeries(BufferHTFSMA, true);
   
   // Step 1: Initialize Engine
   G_ENGINE = new Trader(_Period);
   
   // Step 2: Add Higher Timeframe support to Engine
   if(InpHigherTF != _Period)
      G_ENGINE.add_bar_type(InpHigherTF);
   
   // Step 3: Add Single Actor for Dual TF (Nautilus Parity)
   G_ENGINE.add_actor(new CSMATFVisualizerActor(InpPeriod, InpHigherTF));
   
   // Step 4: Setup DataClient for history backfills
   G_DATA_CLIENT = new DataClient();
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(G_ENGINE != NULL)
   {
      G_ENGINE.stop();
      delete G_ENGINE;
   }
   if(G_DATA_CLIENT != NULL) delete G_DATA_CLIENT;
   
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
   // --- 1. Lifecycle Start (Synchronous Warmup) ---
   // Start the engine in the first OnCalculate call to ensure buffers are allocated.
   static bool first_run = true;
   if(first_run)
   {
      if(G_ENGINE != NULL) G_ENGINE.start();
      first_run = false;
   }

   // --- 2. Interruption Logic ---
   // Simulate intermittent handle_tick calls to test reconnection scenarios
   bool should_call_handle_tick = true;
   
   if(InpEnableInterruption)
   {
      g_tick_counter++;
      
      // Check if we should start an interruption
      if(!g_is_interrupting && (g_tick_counter % InpInterruptionInterval == 0))
      {
         g_is_interrupting = true;
         g_skip_counter = 0;
         PrintFormat("[Interruption Test] Starting interruption at tick %d", g_tick_counter);
      }
      
      // If we're in an interruption, skip handle_tick
      if(g_is_interrupting)
      {
         g_skip_counter++;
         should_call_handle_tick = false;
         
         PrintFormat("[Interruption Test] Skipping handle_tick (%d/%d)", 
                     g_skip_counter, InpInterruptionDuration);
         
         // End interruption after duration
         if(g_skip_counter >= InpInterruptionDuration)
         {
            g_is_interrupting = false;
            PrintFormat("[Interruption Test] Resuming at tick %d", g_tick_counter);
         }
      }
   }

   // --- 3. Call handle_tick (or skip during interruption) ---
   if(should_call_handle_tick && G_ENGINE != NULL)
   {
      G_ENGINE.handle_tick();
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
