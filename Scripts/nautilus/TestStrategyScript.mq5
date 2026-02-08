//+------------------------------------------------------------------+
//|                                           TestStrategyScript.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property script_show_inputs

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/strategy.mqh>

// --- Sample Strategy for Script ---
class TestScriptStrategy : public Strategy
{
public:
   TestScriptStrategy() : Strategy("TestScriptStrategy", PERIOD_CURRENT) {}
   
   virtual void on_start() 
   {
      Print("!!! SCRIPT: Strategy Started. !!!");
   }

   void run_test()
   {
      Print("!!! SCRIPT: Triggering Manual Buy Order... !!!");
      buy(0.01);
      
      Print("!!! SCRIPT: Triggering Manual Sell Order... !!!");
      sell(0.01);
   }
};

void OnStart()
{
   Print("!!! TestStrategyScript: START !!!");
   PrintFormat("!!! Symbol: %s, Period: %d, Account: %lld !!!", _Symbol, _Period, AccountInfoInteger(ACCOUNT_LOGIN));
   
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   PrintFormat("!!! Market: Ask=%.5f, Bid=%.5f !!!", ask, bid);
   
   TestScriptStrategy *strategy = new TestScriptStrategy();
   strategy.on_start();
   
   strategy.run_test();
   
   Print("!!! TestStrategyScript: Waiting for logs to flush... !!!");
   Sleep(2000);
   
   delete strategy;
   Print("!!! TestStrategyScript: END !!!");
}
