//+------------------------------------------------------------------+
//|                                           TestLimitScript.mq5    |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property strict

#include <Nautilus/strategy.mqh>

// Mock strategy to test limit orders
class TestLimitStrategy : public Strategy
{
public:
   TestLimitStrategy() : Strategy("TestLimit", PERIOD_CURRENT) {}
   
   void trigger_limit_buy() {
      double ask = SymbolInfoDouble(m_symbol, SYMBOL_ASK);
      double limit_price = ask - 500 * SymbolInfoDouble(m_symbol, SYMBOL_POINT); // 50 pips below
      PrintFormat("!!! SCRIPT: Triggering limit_buy(0.01, %.5f) !!!", limit_price);
      limit_buy(0.01, limit_price);
   }
};

void OnStart()
{
   Print("!!! TestLimitScript: START !!!");
   
   TestLimitStrategy strategy;
   strategy.trigger_limit_buy();
   
   Print("!!! TestLimitScript: Waiting for logs... !!!");
   Sleep(2000);
   Print("!!! TestLimitScript: END !!!");
}
