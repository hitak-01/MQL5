//+------------------------------------------------------------------+
//|                                              TestLimitEA.mq5     |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property strict

#include <Nautilus/strategy.mqh>

class TestLimitEA_Strategy : public Strategy
{
public:
   TestLimitEA_Strategy() : Strategy("TestLimitEA", PERIOD_CURRENT) {}
   
   virtual void on_tick(const MqlTick &tick) {
      static bool executed = false;
      if (!executed) {
         double ask = tick.ask;
         double limit_price = ask - 500 * SymbolInfoDouble(m_symbol, SYMBOL_POINT);
         PrintFormat("!!! EA: Triggering limit_buy(0.01, %.5f) !!!", limit_price);
         limit_buy(0.01, limit_price);
         executed = true;
         Print("!!! EA: Task Done, removing expert. !!!");
         ExpertRemove();
      }
   }
};

TestLimitEA_Strategy *g_strategy;

int OnInit()
{
   Print("!!! TestLimitEA OnInit !!!");
   g_strategy = new TestLimitEA_Strategy();
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   Print("!!! TestLimitEA OnDeinit !!!");
   if (CheckPointer(g_strategy) == POINTER_DYNAMIC)
      delete g_strategy;
}

void OnTick()
{
   MqlTick tick;
   if (SymbolInfoTick(_Symbol, tick))
      g_strategy.on_tick(tick);
}
