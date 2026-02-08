//+------------------------------------------------------------------+
//|                                              TestCacheScript.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include <nautilus\strategy.mqh>
#include <nautilus\cache.mqh>

// Dummy strategy for verification
class CCacheVerifyStrategy : public CStrategy {
public:
   CCacheVerifyStrategy() : CStrategy("VerifyCache") {}
   
   void run_test() {
      if(CheckPointer(cache) == POINTER_INVALID) {
         Print("[FAIL] Cache pointer is INVALID in strategy!");
         return;
      }
      
      Print("[PASS] Cache pointer is VALID in strategy.");
      
      // Test 1: Order Retrieval
      CArrayObj *orders = cache.orders();
      PrintFormat("[TEST] Cache currently has %d orders.", orders.Total());
      
      for(int i = 0; i < orders.Total(); i++) {
         Order *o = (Order*)orders.At(i);
         PrintFormat("[DATA] Order Ticket: %I64u, Symbol: %s", o.ticket, o.symbol);
      }
      
      // Test 2: Position Retrieval
      Position *pos = cache.get_position(_Symbol);
      if(CheckPointer(pos) != POINTER_INVALID) {
         PrintFormat("[PASS] Found position: %s, Qty: %.2f", pos.symbol, pos.quantity);
      } else {
         Print("[INFO] No position found for current symbol (expected if none added).");
      }
   }
};

void OnStart() {
   Print("=== CCache Verification Start ===");
   
   int file_handle = FileOpen("nautilus_cache_verify.txt", FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(file_handle == INVALID_HANDLE) {
      Print("FAILED to create verification file!");
      return;
   }
   
   FileWrite(file_handle, "CCache Verification Report");
   
   // 1. Create Cache
   CCache *cache = new CCache();
   
   // 2. Add Dummy Data
   Order *o1 = new Order();
   o1.ticket = 111111;
   o1.symbol = "EURUSD";
   o1.side = ORDER_SIDE_BUY;
   cache.add_order(o1);
   
   Order *o2 = new Order();
   o2.ticket = 222222;
   o2.symbol = "GBPUSD";
   o2.side = ORDER_SIDE_SELL;
   cache.add_order(o2);
   
   Position *p1 = new Position();
   p1.symbol = _Symbol;
   p1.side = POSITION_SIDE_LONG;
   p1.quantity = 1.0;
   cache.add_position(p1);
   
   // 3. Create Strategy and wire cache
   CCacheVerifyStrategy *strategy = new CCacheVerifyStrategy();
   strategy.register_base(cache);
   
   // 4. Run Verification (manually check cache via strategy)
   if(CheckPointer(strategy.cache) != POINTER_INVALID) {
      FileWrite(file_handle, "[PASS] Strategy.cache is linked.");
      FileWrite(file_handle, StringFormat("Orders in cache: %d", strategy.cache.orders().Total()));
      Position *p = strategy.cache.get_position(_Symbol);
      if(CheckPointer(p) != POINTER_INVALID) {
         FileWrite(file_handle, StringFormat("[PASS] Position found for %s: %.2f", p.symbol, p.quantity));
      }
   } else {
      FileWrite(file_handle, "[FAIL] Strategy.cache IS NULL.");
   }
   
   // 5. Cleanup
   delete strategy;
   delete cache; 
   
   FileClose(file_handle);
   Print("=== CCache Verification Complete ===");
}
