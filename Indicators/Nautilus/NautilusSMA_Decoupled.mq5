//+------------------------------------------------------------------+
//|                                      NautilusSMA_Decoupled.mq5    |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include "NautilusSMA_Defs.mqh"
#include "../Include/Nautilus/Trader.mqh"
#include "../Include/Nautilus/Indicators/SMA.mqh"
#include "../Include/Nautilus/Visualization/IndicatorProvider.mqh"

// --- input parameters
input int InpPeriod = 20; // SMA Period

/**
 * CSMAParityIndicatorActor
 * This is the only component that needs to change when swapping indicator types.
 */
class CSMAParityIndicatorActor : public CActor
{
private:
   CSMA* m_indicator;

public:
   CSMAParityIndicatorActor(int period) : CActor("VisualizerActor")
   {
      m_indicator = new CSMA(period);
      subscribe_bars(_Symbol);
      
      // Registering the indicator ensures it receives ALL bars (historical or live)
      // via the Actor's standard pipeline (_handle_indicators_for_bar).
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_indicator);
   }
   
   ~CSMAParityIndicatorActor()
   {
      if(CheckPointer(m_indicator) == POINTER_DYNAMIC) delete m_indicator;
   }

   // on_bar is now only for strategy logic. 
   // Indicator updates are handled automatically by the registration above.
   virtual void on_bar(const Bar &bar) override {}

   double value() const { return m_indicator.value(); }
   bool   initialized() const { return m_indicator.initialized(); }
   void   reset() { m_indicator.reset(); }
};

// --- Global Orchestrators
CIndicatorDataProvider*   G_PROVIDER = NULL; // Injection
CSMAParityIndicatorActor* G_ACTOR    = NULL; // Calculation

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, BufferSMA, INDICATOR_DATA);
   
   G_PROVIDER = new CIndicatorDataProvider(_Symbol, _Period);
   G_ACTOR    = new CSMAParityIndicatorActor(InpPeriod);
   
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

   int start = prev_calculated;
   if(start == 0)
   {
      G_ACTOR.reset();
   }
   else
   {
      // Full re-roll for safety in this parity demo
      G_ACTOR.reset();
      start = 0;
   }

   for(int i = start; i < rates_total; i++)
   {
      // 1. INJECT: This synchronously triggers handle_bar in G_ACTOR
      // Because MessageBus::publish is a blocking function call in MQL5,
      // it won't return until all subscribers (the Actor) have finished on_message/handle_bar.
      bool historical = (i < rates_total - 1);
      G_PROVIDER.inject(i, time, open, high, low, close, tick_volume, historical);
      
      // 2. READ: G_ACTOR state is now guaranteed to be updated for bar i
      if(G_ACTOR.initialized())
         BufferSMA[i] = G_ACTOR.value();
      else
         BufferSMA[i] = EMPTY_VALUE;
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
