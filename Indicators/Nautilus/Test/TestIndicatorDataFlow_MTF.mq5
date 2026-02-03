//+------------------------------------------------------------------+
//|                                    TestIndicatorDataFlow_MTF.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>

//--- global strategy instance
Trader *g_trader = NULL;

// Test Actor to verify Multi-Timeframe Data Flow
class MultiTFActor : public Actor
{
public:
   MultiTFActor() : Actor("MultiTFActor", PERIOD_CURRENT) {}
   
   virtual void on_start() override
   {
      // Subscribe to M1, M5, and H1 bars
      subscribe_bars(_Symbol, PERIOD_M1);
      subscribe_bars(_Symbol, PERIOD_M5);
      subscribe_bars(_Symbol, PERIOD_H1);
      
      Print("[Actor] Subscribed to PERIOD_M1, PERIOD_M5, and PERIOD_H1");
   }

   virtual void handle_bar(const Bar &bar, bool historical, string sender_id = "") override
   {
      // Proof of Seamless Data Flow (MTF):
      // Log EVERY bar with its Timeframe and Origin.
      PrintFormat("[Actor] Received %s bar: %s (Historical: %s)", 
                  bar.bar_type.spec.spec,
                  TimeToString((datetime)bar.ts_event), 
                  historical ? "Yes" : "No");
                  
      Actor::handle_bar(bar, historical, sender_id);
   }
   
   // No-op for other handlers
   virtual void on_bar(const Bar &bar) override {} 
};

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("--- Starting MTF Data Flow Alignment Test (Indicator) ---");
   
   // Initialize Trader (Engine)
   g_trader = new Trader();
   
   // Explicitly Register Timeframes to Engine (Prerequisite for generation)
   // NOTE: We must register ALL timeframes that the Actor will subscribe to.
   g_trader.add_bar_type(PERIOD_M1);
   g_trader.add_bar_type(PERIOD_M5);
   g_trader.add_bar_type(PERIOD_H1);
   
   // Initialize and Register Actor
   // The Actor's on_start will subscribe to these bar types.
   MultiTFActor *actor = new MultiTFActor();
   g_trader.add_actor(actor);
   
   // TEST ONLY: Force a 4-hour gap simulation to prove backfill logic works for H1, M5, and M1
   // 4 hours = 14400 seconds. 
   // This guarantees at least 3-4 H1 bars, ~48 M5 bars, ~240 M1 bars.
   Print("[Test] Setting simulation offset to 14400 seconds (4 hours)...");
   g_trader.set_simulation_offset(14400);
   
   // Start the Trader (activates subscriptions)
   // NOTE: Using public API start() instead of on_start()
   g_trader.start();
   
   Print("--- Trader Started. Waiting for OnCalculate ticks... ---");
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_trader != NULL)
   {
      // NOTE: Using public API stop() instead of on_stop()
      g_trader.stop();
      delete g_trader;
      g_trader = NULL;
   }
   Print("--- MTF Data Flow Alignment Test Finished ---");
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
   if(g_trader == NULL) return 0;

   // Heartbeat for engine
   // This drives the MarketData aggregators which in turn generate bars
   g_trader.handle_tick();
   
   return(rates_total);
}
//+------------------------------------------------------------------+
