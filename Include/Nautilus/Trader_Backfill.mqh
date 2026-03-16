//+------------------------------------------------------------------+
//|                                          MarketData_Backfill.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include <Object.mqh>
#include "core.mqh"

/**
 * CMarketDataBackfill - Enhanced version with disconnect tolerance
 * Detects and injects missed bars when handle_tick() resumes after delays.
 */
class CMarketDataBackfill : public CObject
{
private:
   string            m_symbol;
   ENUM_TIMEFRAMES   m_period;
   BarType           m_bt;            
   long              m_next_bar_time; 
   Bar               m_current_bar;   
   bool              m_is_first_tick;
   
   bool              m_synced;
   
   Bar               m_backfill_queue[];
   int               m_backfill_index;
   bool              m_has_backfill;
   bool              m_is_last_historical;
   
   int               m_simulated_offset;

public:
   /**
    * Constructor.
    */
   CMarketDataBackfill(string symbol, ENUM_TIMEFRAMES period)
   {
      m_symbol = symbol;
      m_period = period;
      m_bt.symbol = symbol;
      m_bt.spec.spec = EnumToString(period);
      m_bt.timeframe = (int)period;
      m_is_first_tick = true;
      m_next_bar_time = 0;
      m_backfill_index = 0;
      m_has_backfill = false;
      m_synced = false;
      m_is_last_historical = false;
      m_simulated_offset = 0;
      ArrayResize(m_backfill_queue, 0);
   }

   ENUM_TIMEFRAMES get_period() const { return m_period; }
   bool is_last_bar_historical() const { return m_is_last_historical; }
   bool is_synced() const { return m_synced; }

   void SetSimulationOffset(int offset_seconds)
   {
      m_simulated_offset = offset_seconds;
   }

   /**
    * Perform initial synchronization (High-Water Mark check).
    */
   void sync()
   {
      if(m_synced) return;
      
      datetime last_historic_time = (datetime)SeriesInfoInteger(m_symbol, m_period, SERIES_LASTBAR_DATE);
      
      if(m_simulated_offset > 0)
      {
         last_historic_time = (datetime)((long)last_historic_time - m_simulated_offset);
      }
      
      datetime now_time = TimeCurrent();
      long gap_seconds = (long)now_time - (long)last_historic_time;
      
      if(gap_seconds > PeriodSeconds(m_period))
      {
         int start_bar_idx = iBarShift(m_symbol, m_period, last_historic_time, false);
         
         if(start_bar_idx > 0)
         {
            int bars_to_inject = start_bar_idx;
            ArrayResize(m_backfill_queue, bars_to_inject);
            PrintFormat("[Engine] Backfill Triggered for %s. Injecting %d bars.", EnumToString(m_period), bars_to_inject);
            
            for(int i = 0; i < bars_to_inject; i++)
            {
               int bar_idx = bars_to_inject - i; 
               datetime b_time = (datetime)iTime(m_symbol, m_period, bar_idx);
               
               m_backfill_queue[i].bar_type = m_bt;
               m_backfill_queue[i].open = iOpen(m_symbol, m_period, bar_idx);
               m_backfill_queue[i].high = iHigh(m_symbol, m_period, bar_idx);
               m_backfill_queue[i].low = iLow(m_symbol, m_period, bar_idx);
               m_backfill_queue[i].close = iClose(m_symbol, m_period, bar_idx);
               m_backfill_queue[i].volume = (double)iVolume(m_symbol, m_period, bar_idx);
               m_backfill_queue[i].ts_event = (long)b_time * 1000000000L;
            }
            m_has_backfill = true;
            m_backfill_index = 0;
            m_next_bar_time = (long)iTime(m_symbol, m_period, 0) + PeriodSeconds(m_period);
            m_synced = true;
         }
         else
         {
             return; 
         }
      }
      else
      {
         m_next_bar_time = (long)last_historic_time + PeriodSeconds(m_period);
         m_synced = true;
      }
   }

   /**
    * Update logic called on every tick.
    */
   Bar* update(const MqlTick &tick)
   {
      if(!m_synced) 
      {
         sync();
         if(!m_synced) return NULL;
      }

      if(m_has_backfill && m_backfill_index < ArraySize(m_backfill_queue))
      {
         m_is_last_historical = true;
         m_current_bar = m_backfill_queue[m_backfill_index++];
         
         PrintFormat("[Engine] INJECTING %s: bar time %s, close %.5f (%d/%d)", 
                     EnumToString(m_period), TimeToString((datetime)(m_current_bar.ts_event / 1000000000)), m_current_bar.close, 
                     m_backfill_index, ArraySize(m_backfill_queue));

         if(m_backfill_index >= ArraySize(m_backfill_queue))
         {
            m_has_backfill = false;
            m_backfill_index = 0;
            ArrayResize(m_backfill_queue, 0);
            PrintFormat("[Engine] Backfill for %s completed.", EnumToString(m_period));
         }
         return &m_current_bar;
      }
      
      m_is_last_historical = false;

      if(tick.time < m_next_bar_time) return NULL;

      datetime curr_bar_time = (datetime)iTime(m_symbol, m_period, 0);
      
      if(curr_bar_time >= m_next_bar_time)
      {
         datetime targeted_bar_time = (datetime)(m_next_bar_time - PeriodSeconds(m_period));
         int finalized_idx = iBarShift(m_symbol, m_period, targeted_bar_time, false);
         
         if(finalized_idx >= 1)
         {
            if(finalized_idx > 1)
            {
               int bars_to_inject = finalized_idx;
               ArrayResize(m_backfill_queue, bars_to_inject);
               PrintFormat("[Engine] Gap detected for %s. Injecting %d missed bars.", EnumToString(m_period), bars_to_inject);

               for(int i = 0; i < bars_to_inject; i++)
               {
                  int bar_idx = finalized_idx - i; 
                  datetime b_time = (datetime)iTime(m_symbol, m_period, bar_idx);
                  m_backfill_queue[i].bar_type = m_bt;
                  m_backfill_queue[i].open = iOpen(m_symbol, m_period, bar_idx);
                  m_backfill_queue[i].high = iHigh(m_symbol, m_period, bar_idx);
                  m_backfill_queue[i].low = iLow(m_symbol, m_period, bar_idx);
                  m_backfill_queue[i].close = iClose(m_symbol, m_period, bar_idx);
                  m_backfill_queue[i].volume = (double)iVolume(m_symbol, m_period, bar_idx);
                  m_backfill_queue[i].ts_event = (long)b_time * 1000000000L;
               }
               m_has_backfill = true;
               m_backfill_index = 0;
               m_next_bar_time = (long)curr_bar_time + PeriodSeconds(m_period);
               return update(tick);
            }
            else
            {
               m_current_bar.bar_type = m_bt;
               m_current_bar.open   = iOpen(m_symbol, m_period, finalized_idx);
               m_current_bar.high   = iHigh(m_symbol, m_period, finalized_idx);
               m_current_bar.low    = iLow(m_symbol, m_period, finalized_idx);
               m_current_bar.close   = iClose(m_symbol, m_period, finalized_idx);
               m_current_bar.volume  = (double)iVolume(m_symbol, m_period, finalized_idx);
               m_current_bar.ts_event = (long)(m_next_bar_time - PeriodSeconds(m_period)) * 1000000000L;
               
               PrintFormat("[Engine] FINALIZED: %s bar (Init: %s) finalized at WallTime: %s", 
                           EnumToString(m_period), TimeToString((datetime)(m_current_bar.ts_event / 1000000000)), TimeToString(TimeCurrent(), TIME_SECONDS));
               
               m_next_bar_time = (long)curr_bar_time + PeriodSeconds(m_period);
               return &m_current_bar;
            }
         }
      }
      return NULL;
   }
};
