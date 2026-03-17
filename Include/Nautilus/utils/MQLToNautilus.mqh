//+------------------------------------------------------------------+
//|                                             MQLToNautilus.mqh   |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_MQL_TO_NAUTILUS_MQH
#define NAUTILUS_MQL_TO_NAUTILUS_MQH

#include "../core.mqh"

/**
 * MQLRatesData
 * Helper struct to bundle OHLCV data from OnCalculate arrays.
 */
struct MQLRatesData
{
   datetime time;
   double   open;
   double   high;
   double   low;
   double   close;
   long     tick_volume;
};

/**
 * MQLToNautilusFeed
 * Feeds MQL5 bar/tick data into a Nautilus indicator instance.
 * Automatically handles the edge case of current unconfirmed bars using handle_tick.
 */
template<typename T>
void MQLToNautilusFeed(T *indicator, int i, int rates_total, const BarType &bt, const MQLRatesData &mql)
{
   if(i < rates_total - 1)
   {
      // 1. Confirmed Bar: Physical insertion into history
      Bar bar;
      bar.bar_type = bt;
      bar.open     = mql.open;
      bar.high     = mql.high;
      bar.low      = mql.low;
      bar.close    = mql.close;
      bar.volume   = (double)mql.tick_volume;
      bar.ts_event = (long)mql.time * 1000000000LL;
      bar.ts_init  = bar.ts_event;
      indicator.handle_bar(bar);
   }
   else
   {
      // 2. Unconfirmed (Live) Bar: Calculation only via handle_tick
      MqlTick tick;
      ZeroMemory(tick);
      tick.time = mql.time;
      tick.last = mql.close;
      tick.bid  = mql.close;
      tick.ask  = mql.close;
      indicator.handle_tick(tick);
   }
}

/**
 * NautilusIsConfirmed
 * Returns true if the index is a finalized historical bar.
 */
inline bool NautilusIsConfirmed(int i, int rates_total)
{
   return (i < rates_total - 1);
}

#endif // NAUTILUS_MQL_TO_NAUTILUS_MQH
