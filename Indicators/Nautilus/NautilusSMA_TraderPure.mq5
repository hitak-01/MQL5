//+------------------------------------------------------------------+
//|                                     NautilusSMA_TraderPure.mq5   |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   1

#property indicator_label1  "Nautilus Pure Trader SMA"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrSlateGray, clrOrange // [0]:History, [1]:Live
#property indicator_width1  2

#include "../Include/Nautilus/Trader.mqh"
#include "../Include/Nautilus/Indicators/SMA.mqh"
#include "../Include/Nautilus/DataClient.mqh"

// --- input parameters
input int InpPeriod = 20; // SMA Period
input int InpWarmup = 100; // Warmup bars

// --- indicator buffers
double BufferSMA[];
double BufferColor[];

/**
 * CSMAParityIndicatorActor
 * Extends Actor to map internal SMA values to MQL5 buffers.
 * Uses exactly the same MessageBus flow as the EA.
 */
class CSMAParityIndicatorActor : public CActor
{
private:
   CSMA* m_indicator;

public:
   CSMAParityIndicatorActor(int period, ENUM_TIMEFRAMES tf) : CActor("VisualizerActor", tf)
   {
      m_indicator = new CSMA(period);
      subscribe_bars(_Symbol, tf);
      
      BarType bt(_Symbol, tf);
      register_indicator_for_bars(bt, m_indicator);
   }
   
   ~CSMAParityIndicatorActor()
   {
      if(CheckPointer(m_indicator) == POINTER_DYNAMIC) delete m_indicator;
   }

   // Optional: overleaf strategy logic. Here we just rely on parent handling indicators.
   virtual void on_bar(const Bar &bar) override {}

   /**
    * Direct Message Overload:
    * This allows us to catch the bar index and the historical flag 
    * to update the MQL5 buffers correctly.
    */
   virtual void on_message(const Message &msg) override
   {
      // 1. Let parent route the data to handle_bar and m_indicator
      CActor::on_message(msg);

      // 2. Map the calculated value back to the buffer
      if(StringFind(msg.topic, "data.bars.") == 0 && m_indicator.initialized())
      {
         CBar* cb = (CBar*)msg.data;
         datetime bar_time = (datetime)cb.data.ts_event;
         
         // Find index on chart for this time
         int idx = iBarShift(_Symbol, _Period, bar_time, true);
         if(idx >= 0)
         {
            BufferSMA[idx] = m_indicator.value();
            BufferColor[idx] = msg.historical ? 0.0 : 1.0;
         }
      }
   }
   
   virtual void on_start() override
   {
      PrintFormat("[Strategy] %s Starting... Requesting %d bars.", _Symbol, InpWarmup);
      BarType bt(_Symbol, _Period); 
      request_bars(bt, InpWarmup);
   }

   void reset() { m_indicator.reset(); }
};

// --- Globals (Exactly same as EA)
Trader*     G_ENGINE = NULL;
DataClient* G_DATA_CLIENT = NULL;
CSMAParityIndicatorActor* G_ACTOR = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, BufferSMA, INDICATOR_DATA);
   SetIndexBuffer(1, BufferColor, INDICATOR_COLOR_INDEX);
   
   // --- Fix: Ensure buffers are addressed as series ([0] is newest)
   // to align with iBarShift and Nautilus logic.
   ArraySetAsSeries(BufferSMA, true);
   ArraySetAsSeries(BufferColor, true);
   
   // Step 1: Initialize Player (specify the period we want to calculate for)
   G_ACTOR = new CSMAParityIndicatorActor(InpPeriod, _Period);
   
   // Step 2: Initialize Engine (EA Classes)
   G_ENGINE = new Trader(_Period);
   G_ENGINE.add_actor(G_ACTOR);
   
   // --- MTF Example ---
   // To calculate for another timeframe, we would:
   // G_ENGINE.add_bar_type(PERIOD_H1);
   // Actor* h1_actor = new CSMAParityIndicatorActor(InpPeriod, PERIOD_H1);
   // G_ENGINE.add_actor(h1_actor);
   
   G_ENGINE.set_diagnostic_mode(false);
   
   // Step 3: Initialize DataClient (EA Classes)
   G_DATA_CLIENT = new DataClient();
   
   // Removed G_ENGINE.start() from here to avoid array out of range in Tester.
   // Life-cycle start is now moved to the first OnCalculate call.
   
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
   // We must start the engine here (not in OnInit) because indicator buffers
   // are only guaranteed to be allocated when OnCalculate is first called.
   static bool first_run = true;
   if(first_run)
   {
      if(G_ENGINE != NULL) G_ENGINE.start();
      first_run = false;
   }

   // Step 5: Live Pumping (Exactly same as EA OnTick)
   if(G_ENGINE != NULL)
   {
      G_ENGINE.handle_tick();
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
