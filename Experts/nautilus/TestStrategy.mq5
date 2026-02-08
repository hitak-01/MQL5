//+------------------------------------------------------------------+
//|                                                 TestStrategy.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/strategy.mqh>

// Global variables
Trader      *g_trader = NULL;

// --- Sample Strategy ---
class TestEntryStrategy : public Strategy
{
public:
   // Ensure constructor matches base class signature preference
   TestEntryStrategy() : Strategy("TestEntryStrategy", PERIOD_CURRENT) {}
   
   // Explicit public handler
   virtual void on_start() 
   {
      Print("Strategy Started. Subscribing to ticks...");
      subscribe_ticks(_Symbol); 
   }

   // Explicit public handler
   virtual void on_tick(const MqlTick &tick) 
   { 
      static bool executed = false;
      if (!executed) {
         Print("!!! TRADING TEST: Triggering Buy Order... !!!");
         buy(0.01);
         executed = true;
         Print("!!! TRADING TEST: Task Done, removing expert. !!!");
         ExpertRemove();
      }
   }
   
   // Using exact signature from Strategy class, pointer based
   virtual void on_order_filled(const Order *order) {
      PrintFormat("CONFIRMED: Order Filled! Symbol: %s, Vol: %f", order.symbol, order.quantity);
   }
};

TestEntryStrategy *g_strategy = NULL;

// --- Entry points ---

int OnInit()
{
   Print("!!! TestStrategy EA: INIT START !!!");
   g_trader = new Trader();
   g_strategy = new TestEntryStrategy(); 
   g_trader.add_actor(g_strategy); 
   
   Print("!!! TestStrategy EA: STARTING TRADER !!!");
   g_trader.start();
   
   Print("!!! TestStrategy EA: INIT COMPLETE !!!");
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(g_trader != NULL) { delete g_trader; g_trader = NULL; }
   if(g_strategy != NULL) { delete g_strategy; g_strategy = NULL; } 
   MessageBus::ReleaseInstance();
}

void OnTick()
{
   static int total_ticks = 0;
   total_ticks++;
   if(total_ticks % 100 == 0) PrintFormat("!!! TestStrategy EA: Ticking... (%d) !!!", total_ticks);
   if(g_trader != NULL) g_trader.handle_tick();
}
