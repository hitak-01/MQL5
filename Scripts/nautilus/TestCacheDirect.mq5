//+------------------------------------------------------------------+
//|                                             TestCacheDirect.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include <nautilus\strategy.mqh>
#include <nautilus\cache.mqh>

void OnStart() {
   Print("@@@ CACHE_TEST_START @@@");
   CCache *cache = new CCache();
   
   Order *o = new Order();
   o.ticket = 777;
   o.symbol = "CACHE_TEST";
   cache.add_order(o);
   
   CStrategy *strategy = new CStrategy("TestCache");
   strategy.register_base(cache);
   
   if(CheckPointer(strategy.cache) != POINTER_INVALID) {
      PrintFormat("@@@ RESULT: CACHE_LINKED, ORDERS=%d @@@", strategy.cache.orders().Total());
      Order *o2 = strategy.cache.get_order_by_ticket(777);
      if(CheckPointer(o2) != POINTER_INVALID) {
         PrintFormat("@@@ RESULT: ORDER_FOUND, SYMBOL=%s @@@", o2.symbol);
      }
   } else {
      Print("@@@ RESULT: CACHE_NULL @@@");
   }
   
   delete strategy;
   delete cache;
   Print("@@@ CACHE_TEST_END @@@");
}
