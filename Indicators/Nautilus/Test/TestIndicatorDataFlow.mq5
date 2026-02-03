//+------------------------------------------------------------------+
//|                                        TestIndicatorDataFlow.mq5 |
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

// Test Actor to verify data flow
class TestActor : public Actor
{
public:
   TestActor() : Actor("TestActor", (ENUM_TIMEFRAMES)_Period) {}
   
   virtual void on_start() override
   {
      // Subscribe to bars for the current symbol and timeframe
      subscribe_bars(_Symbol, (ENUM_TIMEFRAMES)_Period);
      PrintFormat("[Actor] Subscribed to %s %s", _Symbol, EnumToString((ENUM_TIMEFRAMES)_Period));
   }

   virtual void handle_bar(const Bar &bar, bool historical, string sender_id = "") override
   {
      // Proof of Seamless Data Flow:
      // Log EVERY bar with its origin flag.
      PrintFormat("[Actor] Received bar: %s (Historical: %s)", 
                  TimeToString((datetime)bar.ts_event), historical ? "Yes" : "No");
                  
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
   Print("--- Starting Data Flow Alignment Test (Indicator) ---");
   
   // Initialize Trader (Engine)
   g_trader = new Trader();
   
   // Initialize and Register Actor
   TestActor *actor = new TestActor();
   g_trader.add_actor(actor);
   
   // TEST ONLY: Force a 1-hour gap simulation to prove backfill logic works even on synced terminals
   Print("[Test] Setting simulation offset to 3600 seconds (1 hour)...");
   g_trader.set_simulation_offset(3600);
   
   // Start the Trader (activates subscriptions)
   g_trader.on_start();
   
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
      g_trader.on_stop();
      delete g_trader;
      g_trader = NULL;
   }
   Print("--- Data Flow Alignment Test Finished ---");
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

   // Construct a tick from the latest OnCalculate data to drive the engine
   // This acts as the "heartbeat" for the Nautilus engine within an Indicator
   MqlTick tick;
   if(!SymbolInfoTick(_Symbol, tick)) return 0;
   
   // Forward tick to Trader
   // Ideally, Trader should handle "OnCalculate" style updates, but for now we simulate via ticks
   // The key is that this function runs on every price update
   g_trader.handle_tick();
   
   // Also explicitly trigger the update loop if needed (Trader might buffer)
   // In this backfill implementation, handle_tick calls md.update() which triggers checks
   
   return(rates_total);
}
//+------------------------------------------------------------------+
