//+------------------------------------------------------------------+
//|                                     NautilusSMA_FinalIndicator.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1

#property indicator_label1  "Nautilus SMA Final"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrOrange
#property indicator_width1  2

#include "../Include/Nautilus/Trader.mqh"
#include "../Include/Nautilus/Indicators/SMA.mqh"
#include "../Include/Nautilus/DataClient.mqh"

// --- input parameters
input int InpPeriod = 20; // SMA Period

// --- indicator buffers
double BufferSMA[];

/**
 * CSMAParityIndicatorActor
 * Specialized Actor that wraps the Nautilus SMA indicator.
 */
class CSMAParityIndicatorActor : public CActor
{
private:
   CSMA* m_sma;

public:
   CSMAParityIndicatorActor(int period) : CActor("SMA_Indicator_Actor")
   {
      m_sma = new CSMA(period);
      // Important: Subscribe to bars for the current symbol
      subscribe_bars(_Symbol);
   }
   
   virtual ~CSMAParityIndicatorActor()
   {
      if(CheckPointer(m_sma) == POINTER_DYNAMIC) delete m_sma;
   }

   /**
    * handle_bar (Nautilus Parity)
    * This is where the internal SMA indicator gets updated.
    */
   virtual void on_bar(const Bar &bar) override
   {
      // Note: base handle_bar already calls _handle_indicators_for_bar
      // but here we manually handle the SMA if we don't use register_indicator_for_bars
      m_sma.handle_bar(bar);
   }

   double value() const { return m_sma.value(); }
   bool   initialized() const { return m_sma.initialized(); }
   void   reset_sma() { m_sma.reset(); }
};

// --- Global Components
Trader*     G_ENGINE = NULL;
DataClient* G_DATA_CLIENT = NULL;
CSMAParityIndicatorActor* G_ACTOR = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, BufferSMA, INDICATOR_DATA);
   
   // 1. Initialize Parity Actor
   G_ACTOR = new CSMAParityIndicatorActor(InpPeriod);
   
   // 2. Initialize Engine (Orchestrator)
   G_ENGINE = new Trader(_Period);
   G_ENGINE.add_actor(G_ACTOR);
   G_ENGINE.set_diagnostic_mode(false);
   
   // 3. Initialize DataClient for backfill support
   G_DATA_CLIENT = new DataClient();
   
   // 4. Start Lifecycle
   G_ENGINE.start();
   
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
   
   // MessageBus Cleanup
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

   // To map the Nautilus Actor's output to the Indicator Buffer,
   // we re-process the flow.
   
   int start = prev_calculated;
   if(start == 0)
   {
      G_ACTOR.reset_sma();
   }
   else
   {
      // For simplicity in this parity demo, we re-run the full series 
      // to ensure buffer indices match exactly with the Actor's internal state.
      // Optimization: use start = prev_calculated - 1 if the actor state is persistent.
      G_ACTOR.reset_sma();
      start = 0;
   }

   BarType bt(_Symbol, _Period);

   for(int i = start; i < rates_total; i++)
   {
      // 1. Convert MQL5 data to Nautilus Bar
      MqlRates r;
      r.time = time[i];
      r.open = open[i];
      r.high = high[i];
      r.low = low[i];
      r.close = close[i];
      r.tick_volume = tick_volume[i];
      
      Bar b = Bar::from_rates(r, bt);
      
      // 2. Inject into the Bus (Simulation of DataClient/Trader push)
      // topic: data.bars.SYMBOL.PERIOD (to match Actor subscription)
      string topic = StringFormat("data.bars.%s.%s", _Symbol, bt.spec.spec);
      
      // historical=true for all except the last one (if it's not finalized)
      bool historical = (i < rates_total - 1);
      MessageBus::GetInstance().publish(topic, new CBar(b), 0, "IndicatorProvider", historical);
      
      // 3. Collect Output from the Actor
      if(G_ACTOR.initialized())
         BufferSMA[i] = G_ACTOR.value();
      else
         BufferSMA[i] = EMPTY_VALUE;
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
