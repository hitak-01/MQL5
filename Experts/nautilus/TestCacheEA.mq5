//+------------------------------------------------------------------+
//|                                                  TestCacheEA.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include <nautilus\strategy.mqh>
#include <nautilus\cache.mqh>

class CCacheVerifyStrategy : public CStrategy {
public:
   CCacheVerifyStrategy() : CStrategy("VerifyCache") {}
   
   void write_report(int file_handle) {
      if(CheckPointer(cache) == POINTER_INVALID) {
         FileWrite(file_handle, "[FAIL] Cache is NULL inside strategy");
         return;
      }
      FileWrite(file_handle, "[PASS] Cache is linked inside strategy");
      FileWrite(file_handle, StringFormat("Cache Orders: %d", cache.orders().Total()));
      FileWrite(file_handle, StringFormat("Cache Positions: %d", cache.positions().Total()));
   }
};

CCache *g_cache;
CCacheVerifyStrategy *g_strategy;

int OnInit() {
   int file_handle = FileOpen("nautilus_cache_proof.txt", FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(file_handle == INVALID_HANDLE) return INIT_FAILED;
   
   FileWrite(file_handle, "CCache EA Verification Proof");
   
   // 1. Setup Cache
   g_cache = new CCache();
   Order *o = new Order();
   o.ticket = 999;
   o.symbol = _Symbol;
   g_cache.add_order(o);
   
   // 2. Setup Strategy
   g_strategy = new CCacheVerifyStrategy();
   g_strategy.register_base(g_cache);
   
   // 3. Verification
   g_strategy.write_report(file_handle);
   
   FileClose(file_handle);
   
   Print("=== CCache Verification Complete (EA) ===");
   ExpertRemove();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   delete g_strategy;
   delete g_cache;
}

void OnTick() {}
