//+------------------------------------------------------------------+
//|                                              TestCacheEntryEA.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include <nautilus\strategy.mqh>
#include <nautilus\cache.mqh>

/**
 * TestStrategy showing standard Nautilus pattern: 
 * checking cache for existing position before entry.
 */
class CCacheEntryStrategy : public CStrategy {
public:
   CCacheEntryStrategy() : CStrategy("CacheEntryCheck") {}
   
   virtual void on_tick(const MqlTick &tick) {
      // 1. Check cache for existing position for this symbol
      Position *pos = cache.get_position(m_symbol);
      
      if(CheckPointer(pos) != POINTER_INVALID && pos.quantity > 0) {
         PrintFormat("[Strategy] %s position ALREADY EXISTS (Qty: %.2f). Skipping entry.", m_symbol, pos.quantity);
         return;
      }
      
      // 2. If no position, proceed with entry
      PrintFormat("[Strategy] %s no position in cache. Proceeding with BUY.", m_symbol);
      buy(0.01);
      
      // 3. Manually update cache for this test (since we don't have ExecutionEngine events yet)
      Position *new_pos = new Position();
      new_pos.symbol = m_symbol;
      new_pos.side = POSITION_SIDE_LONG;
      new_pos.quantity = 0.01;
      cache.add_position(new_pos);
      
      Print("[Strategy] Simulated position added to cache.");
   }
};

CCache *g_cache;
CCacheEntryStrategy *g_strategy;

int OnInit() {
   g_cache = new CCache();
   g_strategy = new CCacheEntryStrategy();
   g_strategy.register_base(g_cache);
   
   Print("=== Cache Entry Check EA Started ===");
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) {
   delete g_strategy;
   delete g_cache;
}

void OnTick() {
   MqlTick tick;
   if(SymbolInfoTick(_Symbol, tick)) {
      g_strategy.on_tick(tick);
   }
}
