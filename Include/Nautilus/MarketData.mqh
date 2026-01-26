//+------------------------------------------------------------------+
//|                                                   MarketData.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include "core.mqh"

/**
 * CMarketData identifies bar completion and aggregates price data.
 * Mirrors the Nautilus Trader DataEngine role.
 * Optimized for high-frequency tick data.
 */
class CMarketData : public CObject
{
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_period;
   BarType           m_bt;            // Nautilus Parity
   long              m_next_bar_time; // Integer comparison for performance
   Bar               m_current_bar;   // Finalized bar storage
   bool              m_is_first_tick;

public:
   /**
    * Constructor.
    */
   CMarketData(string symbol, ENUM_TIMEFRAMES period)
   {
      m_symbol = symbol;
      m_period = period;
      m_bt.symbol = symbol;
      m_bt.spec.spec = EnumToString(period);
      m_bt.timeframe = (int)period;
      m_is_first_tick = true;
      m_next_bar_time = 0;
   }

   /**
    * Returns the period (timeframe) this aggregator is gathering for.
    */
   ENUM_TIMEFRAMES get_period() const { return m_period; }

   /**
    * Update logic called on every tick.
    * Returns a pointer to a completed Bar if one just finished, else NULL.
    */
   Bar* update(const MqlTick &tick)
   {
      // 1. Initial next bar time calculation
      if(m_is_first_tick)
      {
         datetime server_time = (datetime)SeriesInfoInteger(m_symbol, m_period, SERIES_LASTBAR_DATE);
         m_next_bar_time = (long)server_time + PeriodSeconds(m_period);
         m_is_first_tick = false;
      }

      // 2. High-Performance Step (99% of ticks)
      if(tick.time < m_next_bar_time)
      {
         return NULL;
      }

      // 3. Potential Bar Finalization (tick.time >= m_next_bar_time)
      // Check iTime for definitive synchronization (handles weekend gaps/interruptions)
      datetime last_bar_time = (datetime)iTime(m_symbol, m_period, 1);
      
      // If the actual completed bar's close time (last_bar_time + Period) matches or passed
      // our expected next_bar_time, we finalize it.
      if((long)last_bar_time + PeriodSeconds(m_period) >= m_next_bar_time)
      {
         // Fetch finalized data for previous bar (index 1)
         m_current_bar.bar_type = m_bt;
         m_current_bar.open   = iOpen(m_symbol, m_period, 1);
         m_current_bar.high   = iHigh(m_symbol, m_period, 1);
         m_current_bar.low    = iLow(m_symbol, m_period, 1);
         m_current_bar.close   = iClose(m_symbol, m_period, 1);
         m_current_bar.volume  = (double)iVolume(m_symbol, m_period, 1);
         m_current_bar.ts_event = (long)last_bar_time;
         
         // Update for next expected bar
         m_next_bar_time = (long)iTime(m_symbol, m_period, 0) + PeriodSeconds(m_period);
         
         return &m_current_bar;
      }

      return NULL;
   }
};
//+------------------------------------------------------------------+
