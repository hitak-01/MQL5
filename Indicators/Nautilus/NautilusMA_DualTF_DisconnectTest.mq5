//+------------------------------------------------------------------+
//|                              NautilusMA_DualTF_DisconnectTest.mq5|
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
input ENUM_TIMEFRAMES InpBaseTF = PERIOD_M5;   // Base Timeframe (5分足)
input ENUM_TIMEFRAMES InpHigherTF = PERIOD_H1; // Higher Timeframe (1時間足)
input int InpWarmup = 100;            // Warmup bars

// --- Disconnect Simulation Parameters
input int InpSkipPattern = 3;         // Skip Pattern (N回に1回スキップ, 0=無効)
input int InpSkipDuration = 5;        // Skip Duration (連続スキップ回数)
input bool InpEnableRandomSkip = false; // Enable Random Skip
input int InpRandomSkipPercent = 30;  // Random Skip Percentage (0-100)
input bool InpEnableLogging = true;   // Enable Detailed Logging

// --- indicator buffers
double BufferBaseSMA[];
double BufferHTFSMA[];

// --- Disconnect simulation state
static int g_tick_counter = 0;
static int g_skip_counter = 0;
static bool g_in_skip_mode = false;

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
   ENUM_TIMEFRAMES   m_base_tf;
   ENUM_TIMEFRAMES   m_htf;

public:
   CSMATFVisualizerActor(int period, ENUM_TIMEFRAMES base_tf, ENUM_TIMEFRAMES htf) : CActor("DualTFVisualizer", base_tf)
   {
      m_base_tf = base_tf;
      m_htf = htf;
      
      // 1. Base TF SMA
      m_base_sma = new CSMA(period);
      subscribe_bars(_Symbol, base_tf);
      BarType bt_base(_Symbol, base_tf);
      register_indicator_for_bars(bt_base, m_base_sma);
      
      // 2. Higher TF SMA
      if(htf != base_tf)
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
         bool is_htf = (cb.data.bar_type.timeframe == (int)m_htf && m_htf != m_base_tf);
         
         double val = is_htf ? m_htf_sma.value() : m_base_sma.value();
         
         if(val == 0) return;

         // Mapping logic - チャートは常にベースTFで表示
         int start_idx = iBarShift(_Symbol, m_base_tf, bar_time, false);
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
         
         if(InpEnableLogging)
         {
            string tf_label = is_htf ? "HTF" : "BASE";
            PrintFormat("[Actor] %s Bar: time=%s, val=%.5f, idx=%d", 
                       tf_label, TimeToString(bar_time), val, start_idx);
         }
      }
   }
   
   virtual void on_start() override
   {
      Print("[Actor] on_start: Requesting bars...");
      BarType bt_base(_Symbol, m_base_tf); 
      request_bars(bt_base, InpWarmup);
      
      if(m_htf != m_base_tf)
      {
         BarType bt_htf(_Symbol, m_htf);
         request_bars(bt_htf, InpWarmup);
      }
   }
};

// --- Globals
Trader*     G_ENGINE = NULL;
DataClient* G_DATA_CLIENT = NULL;

//+------------------------------------------------------------------+
//| Disconnect Simulation Logic                                      |
//+------------------------------------------------------------------+
bool ShouldSkipThisTick()
{
   g_tick_counter++;
   
   // Random Skip Mode
   if(InpEnableRandomSkip)
   {
      int random_val = MathRand() % 100;
      if(random_val < InpRandomSkipPercent)
      {
         if(InpEnableLogging)
            PrintFormat("[DISCONNECT] Random skip at tick #%d (random=%d < %d%%)", 
                       g_tick_counter, random_val, InpRandomSkipPercent);
         return true;
      }
   }
   
   // Pattern-based Skip Mode
   if(InpSkipPattern > 0)
   {
      // Enter skip mode every N ticks
      if(!g_in_skip_mode && (g_tick_counter % InpSkipPattern == 0))
      {
         g_in_skip_mode = true;
         g_skip_counter = 0;
         if(InpEnableLogging)
            PrintFormat("[DISCONNECT] Entering skip mode at tick #%d (pattern=%d)", 
                       g_tick_counter, InpSkipPattern);
      }
      
      // Stay in skip mode for InpSkipDuration ticks
      if(g_in_skip_mode)
      {
         g_skip_counter++;
         if(g_skip_counter >= InpSkipDuration)
         {
            g_in_skip_mode = false;
            if(InpEnableLogging)
               PrintFormat("[DISCONNECT] Exiting skip mode after %d ticks", InpSkipDuration);
            return false;
         }
         return true;
      }
   }
   
   return false;
}

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   PrintFormat("[Indicator] OnInit for %s, Base=%s, HTF=%s", 
              _Symbol, EnumToString(InpBaseTF), EnumToString(InpHigherTF));
   PrintFormat("[Indicator] Disconnect Test: SkipPattern=%d, SkipDuration=%d, RandomSkip=%s (%d%%)",
              InpSkipPattern, InpSkipDuration, 
              InpEnableRandomSkip ? "ON" : "OFF", InpRandomSkipPercent);
              
   SetIndexBuffer(0, BufferBaseSMA, INDICATOR_DATA);
   SetIndexBuffer(1, BufferHTFSMA, INDICATOR_DATA);
   
   // --- Fix: Ensure buffers are addressed as series ([0] is newest)
   // to align with iBarShift and Nautilus logic.
   ArraySetAsSeries(BufferBaseSMA, true);
   ArraySetAsSeries(BufferHTFSMA, true);
   
   // Step 1: Initialize Engine with Base Timeframe
   G_ENGINE = new Trader(InpBaseTF);
   
   // Step 2: Add Higher Timeframe support to Engine
   if(InpHigherTF != InpBaseTF)
      G_ENGINE.add_bar_type(InpHigherTF);
   
   // Step 3: Add Single Actor for Dual TF (Nautilus Parity)
   G_ENGINE.add_actor(new CSMATFVisualizerActor(InpPeriod, InpBaseTF, InpHigherTF));
   
   // Step 4: Setup DataClient for history backfills
   G_DATA_CLIENT = new DataClient();
   
   // Reset counters
   g_tick_counter = 0;
   g_skip_counter = 0;
   g_in_skip_mode = false;
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   PrintFormat("[Indicator] OnDeinit: Total ticks processed=%d", g_tick_counter);
   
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

   // --- 2. Disconnect Simulation ---
   // Skip handle_tick() to simulate network disconnection
   if(ShouldSkipThisTick())
   {
      if(InpEnableLogging)
         PrintFormat("[SKIP] Tick #%d skipped (simulating disconnect)", g_tick_counter);
      return(rates_total);
   }

   // --- 3. Normal Processing ---
   // Pure Trader approach: drive calculation via handle_tick
   if(G_ENGINE != NULL)
   {
      if(InpEnableLogging && (g_tick_counter % 10 == 0))
         PrintFormat("[PROCESS] Tick #%d processing normally", g_tick_counter);
      
      G_ENGINE.handle_tick();
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
