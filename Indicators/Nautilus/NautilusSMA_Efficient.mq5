//+------------------------------------------------------------------+
//|                                     NautilusSMA_Efficient.mq5    |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   1

#property indicator_label1  "Nautilus Efficient SMA"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrSlateGray, clrOrange // [0]:History, [1]:Live
#property indicator_width1  2

#include "../Include/Nautilus/Trader.mqh"
#include "../Include/Nautilus/Indicators/SMA.mqh"
#include "../Include/Nautilus/Visualization/IndicatorProvider.mqh"

// --- input parameters
input int InpPeriod = 20; // SMA Period

// --- indicator buffers
double BufferSMA[];
double BufferColor[];

/**
 * CVisualizerActor
 * Maintains the internal Nautilus SMA state.
 */
class CVisualizerActor : public CActor
{
private:
   CSMA* m_indicator;

public:
   CVisualizerActor(int period) : CActor("VisualizerActor")
   {
      m_indicator = new CSMA(period);
      subscribe_bars(_Symbol);
      
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_indicator);
   }
   
   ~CVisualizerActor()
   {
      if(CheckPointer(m_indicator) == POINTER_DYNAMIC) delete m_indicator;
   }

   virtual void on_bar(const Bar &bar) override {}

   double value() const { return m_indicator.value(); }
   bool   initialized() const { return m_indicator.initialized(); }
   void   reset() { m_indicator.reset(); }
};

// --- Globals
CIndicatorDataProvider*   G_PROVIDER = NULL;
CVisualizerActor*         G_ACTOR    = NULL;
datetime                  G_SESSION_START;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, BufferSMA, INDICATOR_DATA);
   SetIndexBuffer(1, BufferColor, INDICATOR_COLOR_INDEX);
   
   G_PROVIDER = new CIndicatorDataProvider(_Symbol, _Period);
   G_ACTOR    = new CVisualizerActor(InpPeriod);
   G_SESSION_START = TimeCurrent();
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(CheckPointer(G_PROVIDER) == POINTER_DYNAMIC) delete G_PROVIDER;
   if(CheckPointer(G_ACTOR) == POINTER_DYNAMIC) delete G_ACTOR;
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
   if(rates_total < InpPeriod) return(0);

   // --- 1. Efficient Loop Control ---
   // We only process the bars that haven't been finalized yet.
   int start = prev_calculated - 1;
   if(start < 0) 
   {
      G_ACTOR.reset();
      start = 0;
   }

   // --- 2. Main Processing Loop ---
   for(int i = start; i < rates_total; i++)
   {
      // A. Identify if this bar is "Historical" (from before the indicator started)
      // or "Live" (received during this session).
      bool is_historical_data = (time[i] < G_SESSION_START);
      
      // B. Identify if this is the "Current" (unfinalized) bar on the chart right now.
      bool is_live_bar = (i == rates_total - 1);

      // C. Decoupled Injection: 
      // In Nautilus, we only "Finalize" a bar once. 
      // In MQL5 OnCalculate, index i < rates_total - 1 is GUARANTEED finalized.
      if(!is_live_bar)
      {
         // We only inject finalized bars into the Actor to keep state consistent.
         // IndicatorProvider.inject is synchronous.
         G_PROVIDER.inject(i, time, open, high, low, close, tick_volume, is_historical_data);
         
         // Store computed value and fixed color (Gray for history, Orange for session-lived)
         BufferSMA[i] = G_ACTOR.value();
         BufferColor[i] = is_historical_data ? 0.0 : 1.0;
      }
      else
      {
         // For the LIVE bar, we don't 'inject' it permanently into the Actor yet 
         // (to avoid double-counting on next tick). 
         // We just use a temporary calculation or show the last known value.
         // To stay efficient, we can either use the last Value:
         BufferSMA[i] = G_ACTOR.value();
         BufferColor[i] = 1.0; // Always Orange for the active bar
      }
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
