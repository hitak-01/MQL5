//+------------------------------------------------------------------+
//|                                         TestParityScript.mq5     |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property strict

#include <Nautilus/strategy.mqh>

// Mock/Test strategy using parity methods
class TestParityStrategy : public Strategy
{
public:
   TestParityStrategy() : Strategy("TestParity", PERIOD_CURRENT) {}
   
   void trigger_buy() {
      Print("!!! SCRIPT: Triggering buy(0.01) via base class parity method !!!");
      buy(0.01);
   }
};

void OnStart()
{
   Print("!!! TestParityScript: START !!!");
   
   TestParityStrategy strategy;
   strategy.trigger_buy();
   
   Print("!!! TestParityScript: Waiting for logs... !!!");
   Sleep(2000);
   Print("!!! TestParityScript: END !!!");
}
