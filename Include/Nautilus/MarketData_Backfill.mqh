//+------------------------------------------------------------------+
//|                                          MarketData_Backfill.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property once
#include <Object.mqh>
#include "core.mqh"

/**
 * CMarketDataBackfill - Robust bar data provider with automatic gap detection.
 * 
 * Key Features:
 * - Initial synchronization: Detects missing bars on startup
 * - Runtime gap detection: Automatically fills bars skipped during connection drops
 * - Historical flag: Marks backfilled bars for indicator warm-up vs live trading
 * 
 * Usage:
 *   CMarketDataBackfill md("EURUSD", PERIOD_M1);
 *   while(tick) {
 *      Bar* bar = md.update(tick);
 *      if(bar) publish(bar, md.is_historical());
 *   }
 */
class CMarketDataBackfill : public CObject
{
private:
   // === Configuration ===
   string            m_symbol;
   ENUM_TIMEFRAMES   m_period;
   int               m_period_seconds;
   BarType           m_bar_type;
   
   // === State Tracking ===
   bool              m_is_synced;
   long              m_next_bar_time_sec;    // Expected time of next bar open
   
   // === Backfill Queue ===
   Bar               m_queue[];
   int               m_queue_index;
   bool              m_is_delivering_historical;
   
   // === Output Buffer ===
   Bar               m_output_bar;
   
   // === Debug/Simulation ===
   int               m_simulated_offset_sec;

public:
   //+------------------------------------------------------------------+
   //| Constructor                                                       |
   //+------------------------------------------------------------------+
   CMarketDataBackfill(string symbol, ENUM_TIMEFRAMES period)
   {
      m_symbol = symbol;
      m_period = period;
      m_period_seconds = PeriodSeconds(period);
      
      // Initialize BarType
      m_bar_type.symbol = symbol;
      m_bar_type.spec.spec = EnumToString(period);
      m_bar_type.timeframe = (int)period;
      
      // Reset state
      m_is_synced = false;
      m_next_bar_time_sec = 0;
      m_queue_index = 0;
      m_is_delivering_historical = false;
      m_simulated_offset_sec = 0;
      ArrayResize(m_queue, 0);
   }

   //+------------------------------------------------------------------+
   //| Accessors                                                         |
   //+------------------------------------------------------------------+
   ENUM_TIMEFRAMES get_period() const { return m_period; }
   bool is_historical() const { return m_is_delivering_historical; }
   void set_simulation_offset(int seconds) { m_simulated_offset_sec = seconds; }

   //+------------------------------------------------------------------+
   //| Main Update - Call on every tick                                  |
   //+------------------------------------------------------------------+
   Bar* update(const MqlTick &tick)
   {
      // Step 1: Ensure initial sync
      if(!m_is_synced)
      {
         _perform_initial_sync();
         if(!m_is_synced) return NULL;
      }
      
      // Step 2: Deliver queued historical bars first
      if(_has_queued_bars())
      {
         return _dequeue_bar();
      }
      
      // Step 3: Check for new finalized bar(s)
      return _check_and_finalize_bars(tick.time);
   }

private:
   //+------------------------------------------------------------------+
   //| Initial Synchronization - Detects startup gap                     |
   //+------------------------------------------------------------------+
   void _perform_initial_sync()
   {
      datetime last_bar_time = _get_last_bar_time();
      if(last_bar_time == 0) return; // History not ready
      
      datetime now = TimeCurrent();
      if(m_simulated_offset_sec > 0)
         now = (datetime)((long)now - m_simulated_offset_sec);
      
      long gap_seconds = (long)now - (long)last_bar_time;
      
      if(gap_seconds > m_period_seconds)
      {
         // Gap detected - queue historical bars
         int start_idx = iBarShift(m_symbol, m_period, last_bar_time, false);
         if(start_idx > 0)
         {
            _queue_bars_from_indices(start_idx, 1);
            PrintFormat("[BACKFILL] %s: Initial sync - queued %d bars", 
                        EnumToString(m_period), start_idx);
         }
      }
      
      // Set next expected bar time
      datetime current_bar_open = (datetime)iTime(m_symbol, m_period, 0);
      m_next_bar_time_sec = (long)current_bar_open + m_period_seconds;
      m_is_synced = true;
   }

   //+------------------------------------------------------------------+
   //| Runtime Gap Detection - Called on each tick                       |
   //+------------------------------------------------------------------+
   Bar* _check_and_finalize_bars(datetime tick_time)
   {
      // Early exit: Bar not yet complete
      if((long)tick_time < m_next_bar_time_sec)
         return NULL;
      
      datetime current_bar_open = (datetime)iTime(m_symbol, m_period, 0);
      
      // Bar has changed - finalize the previous bar(s)
      if((long)current_bar_open >= m_next_bar_time_sec)
      {
         // Calculate which bar we expected to finalize
         datetime expected_close_time = (datetime)(m_next_bar_time_sec - m_period_seconds);
         int finalized_idx = iBarShift(m_symbol, m_period, expected_close_time, false);
         
         if(finalized_idx >= 1)
         {
            if(finalized_idx > 1)
            {
               // Multiple bars missed - queue them
               _queue_bars_from_indices(finalized_idx, 1);
               PrintFormat("[BACKFILL] %s: Gap detected - queued %d missed bars", 
                           EnumToString(m_period), finalized_idx);
               
               m_next_bar_time_sec = (long)current_bar_open + m_period_seconds;
               return _dequeue_bar();
            }
            else
            {
               // Single bar finalized (normal case)
               m_is_delivering_historical = false;
               _build_bar_from_index(1, m_output_bar);
               m_next_bar_time_sec = (long)current_bar_open + m_period_seconds;
               return &m_output_bar;
            }
         }
      }
      
      return NULL;
   }

   //+------------------------------------------------------------------+
   //| Queue Helpers                                                     |
   //+------------------------------------------------------------------+
   bool _has_queued_bars() const
   {
      return (m_queue_index < ArraySize(m_queue));
   }
   
   Bar* _dequeue_bar()
   {
      m_is_delivering_historical = true;
      m_output_bar = m_queue[m_queue_index++];
      
      if(m_queue_index >= ArraySize(m_queue))
      {
         // Queue exhausted
         ArrayResize(m_queue, 0);
         m_queue_index = 0;
         PrintFormat("[BACKFILL] %s: Backfill queue delivered", EnumToString(m_period));
      }
      
      return &m_output_bar;
   }
   
   void _queue_bars_from_indices(int from_idx, int to_idx)
   {
      int count = from_idx - to_idx + 1;
      ArrayResize(m_queue, count);
      
      for(int i = 0; i < count; i++)
      {
         int bar_idx = from_idx - i;
         _build_bar_from_index(bar_idx, m_queue[i]);
      }
      m_queue_index = 0;
   }

   //+------------------------------------------------------------------+
   //| Bar Construction                                                  |
   //+------------------------------------------------------------------+
   void _build_bar_from_index(int idx, Bar &bar)
   {
      bar.bar_type = m_bar_type;
      bar.open     = iOpen(m_symbol, m_period, idx);
      bar.high     = iHigh(m_symbol, m_period, idx);
      bar.low      = iLow(m_symbol, m_period, idx);
      bar.close    = iClose(m_symbol, m_period, idx);
      bar.volume   = (double)iVolume(m_symbol, m_period, idx);
      bar.ts_event = (long)iTime(m_symbol, m_period, idx) * 1000000000LL;
      bar.ts_init  = bar.ts_event;
   }

   //+------------------------------------------------------------------+
   //| Utility                                                           |
   //+------------------------------------------------------------------+
   datetime _get_last_bar_time()
   {
      return (datetime)SeriesInfoInteger(m_symbol, m_period, SERIES_LASTBAR_DATE);
   }
};
