//+------------------------------------------------------------------+
//|                      NautilusMA_DualTF_BackfillTest.mq5          |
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

#include "../Include/Nautilus/Trader_Backfill.mqh"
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
      CActor::on_message(msg);

      if(StringFind(msg.topic, "data.bars.") == 0)
      {
         CBar* cb = (CBar*)msg.data;
         datetime bar_time = (datetime)cb.data.ts_event;
         bool is_htf = (cb.data.bar_type.timeframe == (int)m_htf && m_htf != m_base_tf);
         double val = is_htf ? m_htf_sma.value() : m_base_sma.value();
         
         int start_idx = iBarShift(_Symbol, m_base_tf, bar_time, false);
         int end_idx = is_htf ? 0 : start_idx; 
         
         if(InpEnableLogging)
         {
            PrintFormat("[Indicator] Msg: %s, Time: %s, Val: %.5f, Index: %d~%d", 
                        msg.topic, TimeToString(bar_time), val, end_idx, start_idx);
         }

         if(val == 0) 
         {
            PrintFormat("[Indicator] WARNING: SMA value is 0.0 for topic: %s at %s", msg.topic, TimeToString(bar_time));
            return;
         }

         if(start_idx < 0) 
         {
            PrintFormat("[Indicator] ERROR: iBarShift failed (idx < 0) for %s at %s", msg.topic, TimeToString(bar_time));
            return;
         }
         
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
Trader*         G_ENGINE = NULL;
DataClient*     G_DATA_CLIENT = NULL;

//+------------------------------------------------------------------+
//| Disconnect Simulation Logic                                      |
//+------------------------------------------------------------------+
bool ShouldSkipThisTick()
{
   g_tick_counter++;
   
   if(InpSkipPattern > 0)
   {
      if(!g_in_skip_mode && (g_tick_counter % InpSkipPattern == 0))
      {
         g_in_skip_mode = true;
         g_skip_counter = 0;
      }
      
      if(g_in_skip_mode)
      {
         g_skip_counter++;
         if(g_skip_counter >= InpSkipDuration)
         {
            g_in_skip_mode = false;
            return false;
         }
         return true;
      }
   }
   
   if(InpEnableRandomSkip && (MathRand() % 100 < InpRandomSkipPercent)) return true;
   
   return false;
}

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, BufferBaseSMA, INDICATOR_DATA);
   SetIndexBuffer(1, BufferHTFSMA, INDICATOR_DATA);
   
   ArraySetAsSeries(BufferBaseSMA, true);
   ArraySetAsSeries(BufferHTFSMA, true);
   
   G_ENGINE = new Trader(InpBaseTF);
   G_ENGINE.set_diagnostic_mode(InpEnableLogging);
   
   if(InpHigherTF != InpBaseTF) G_ENGINE.add_bar_type(InpHigherTF);
   G_ENGINE.add_actor(new CSMATFVisualizerActor(InpPeriod, InpBaseTF, InpHigherTF));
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
   static bool first_run = true;
   if(first_run)
   {
      if(G_ENGINE != NULL) G_ENGINE.start();
      first_run = false;
   }

   if(ShouldSkipThisTick()) return(rates_total);

   if(G_ENGINE != NULL)
   {
      G_ENGINE.handle_tick();
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
