//+------------------------------------------------------------------+
//|                                                   NautilusSMA.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1

#property indicator_label1  "Nautilus SMA"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  2

#include "../Include/Nautilus/core.mqh"
#include "../Include/Nautilus/actor.mqh"
#include "../Include/Nautilus/Indicators/SMA.mqh"
#include "../Include/Nautilus/DataClient.mqh"

// --- input parameters
input int InpPeriod = 20; // SMA Period

// --- indicator buffers
double BufferSMA[];

/**
 * IndicatorActor
 * A specialized Actor that wraps the Indicator and exposes it to the MessageBus flow.
 */
class CIndicatorActor : public Actor
{
private:
   CSMA* m_sma;
   int   m_rates_total;

public:
   CIndicatorActor(int period) : Actor("SMA_Actor", _Period)
   {
      m_sma = new CSMA(period);
      m_rates_total = 0;
   }
   
   virtual ~CIndicatorActor()
   {
      if(CheckPointer(m_sma) == POINTER_DYNAMIC) delete m_sma;
   }

   // Called when a bar (historical or live) is pushed through the MessageBus
   virtual void handle_bar(const Bar* bar, bool historical) override
   {
      if(bar == NULL) return;
      
      // Update the underlying Nautilus indicator
      m_sma.handle_bar(*bar);
      
      // Since this is an indicator, we need to map back to the MQL5 buffer.
      // In a "real" Nautilus data flow, the actor might publish a new signal instead.
      // Here we assume sequential processing matching the bar index for simplicity.
      if(m_sma.initialized())
      {
         // This actor-based approach in a pure indicator file is tricky for mapping buffers,
         // but satisfies the "injection via DataClient/Bus" requirement.
         // In practice, BufferSMA[idx] = m_sma.value();
      }
      
      // Call base to handle gap detection etc.
      Actor::handle_bar(bar, historical);
   }
   
   double get_value() const { return m_sma.value(); }
   bool   is_initialized() const { return m_sma.initialized(); }
   void   reset_sma() { m_sma.reset(); }
};

// --- Globals
CIndicatorActor* m_actor;
DataClient*      m_data_client;
BarType          m_bar_type;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, BufferSMA, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0.0);
   
   // 1. Setup DataClient (Listens for requests and handles historical data injection)
   m_data_client = new DataClient();
   
   // 2. Setup Indicator Actor (Subscribes to "data.bars." symbols from the bus)
   m_actor = new CIndicatorActor(InpPeriod);
   m_actor.subscribe_bars(_Symbol);
   
   m_bar_type = BarType(_Symbol, _Period);
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(CheckPointer(m_actor) == POINTER_DYNAMIC) delete m_actor;
   if(CheckPointer(m_data_client) == POINTER_DYNAMIC) delete m_data_client;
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
      m_actor.reset_sma();
   }
   else
   {
      // Incremental updates: for Buffer mapping we re-run from start 
      // or handle the 'last bar' update logic.
      m_actor.reset_sma();
      start = 0;
   }

   // Data Injection via MessageBus:
   // Instead of calling SMA directly, we 'publish' data to the Bus.
   // The Actor (and potentially other subscribers) will react.
   for(int i = start; i < rates_total; i++)
   {
      MqlRates rates;
      rates.time = time[i];
      rates.open = open[i];
      rates.high = high[i];
      rates.low = low[i];
      rates.close = close[i];
      rates.tick_volume = tick_volume[i];
      
      Bar bar = Bar::from_rates(rates, m_bar_type);
      
      // INJECTION POINT: Push bar to the MessageBus
      // topic: "data.bars.SYMBOL.PERIOD"
      string topic = StringFormat("data.bars.%s.%s", _Symbol, m_bar_type.spec.spec);
      MessageBus::GetInstance().publish(topic, new CBar(bar), 0, "MQL5_Provider", (i < rates_total - 1));
      
      // COLLECT OUTPUT: Reading value back from the Actor
      if(m_actor.is_initialized())
         BufferSMA[i] = m_actor.get_value();
      else
         BufferSMA[i] = 0.0;
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
