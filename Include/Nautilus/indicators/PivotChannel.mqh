//+------------------------------------------------------------------+
//|                                               PivotChannel.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

#define PIVOT_MAX_HISTORY 100

/**
 * PivotLevels
 * Structure to hold pivot levels for a specific day
 */
struct PivotLevels
{
   double pp, r1, r2, s1, s2;
   double m1, m2, m3, m4;
};

/**
 * PivotEntry
 * Entry for historical storage
 */
struct PivotEntry
{
   datetime day_time;
   PivotLevels levels;
};

/**
 * CPivotChannel
 * Daily Pivot Point implementation with historical storage.
 * Stores pivot levels for each day and provides lookup by date.
 */
class CPivotChannel : public CIndicator
{
private:
   
   PivotEntry m_history[];
   int m_history_count;
   
   bool m_initialized;
   bool m_has_inputs;

   void add_pivot(datetime day_time, const PivotLevels &levels)
   {
      // Simple linear storage - find or add
      for(int i = 0; i < m_history_count; i++)
      {
         if(m_history[i].day_time == day_time)
         {
            m_history[i].levels = levels;
            return;
         }
      }
      
      // Add new entry
      // Add new entry
      if(m_history_count < PIVOT_MAX_HISTORY)
      {
         m_history[m_history_count].day_time = day_time;
         m_history[m_history_count].levels = levels;
         m_history_count++;
      }
      else
      {
         // History full, shift left to make space (FIFO)
         for(int k = 0; k < m_history_count - 1; k++)
            m_history[k] = m_history[k+1];
            
         m_history[m_history_count - 1].day_time = day_time;
         m_history[m_history_count - 1].levels = levels;
      }
   }

public:
   CPivotChannel()
   {
      ArrayResize(m_history, PIVOT_MAX_HISTORY);
      reset();
   }

   virtual void reset() override
   {
      m_history_count = 0;
      m_initialized = false;
      m_has_inputs = false;
   }

   /**
    * handle_bar
    * When receiving a DAILY bar, calculate pivot levels.
    * Stored by the bar's own date; lookup finds the most recent entry
    * strictly before the target day (handles weekend gaps).
    */
   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;
      
      // Store by this bar's own day
      datetime bar_time = (datetime)(bar.ts_event / 1000000000LL);
      datetime day_start = bar_time - (bar_time % PeriodSeconds(PERIOD_D1));
      
      PivotLevels levels;
      levels.pp = (bar.high + bar.low + bar.close) / 3.0;
      levels.r1 = 2.0 * levels.pp - bar.low;
      levels.s1 = 2.0 * levels.pp - bar.high;
      levels.r2 = levels.pp + (bar.high - bar.low);
      levels.s2 = levels.pp - (bar.high - bar.low);
      levels.m1 = (levels.s1 + levels.s2) / 2.0;
      levels.m2 = (levels.s1 + levels.pp) / 2.0;
      levels.m3 = (levels.r1 + levels.pp) / 2.0;
      levels.m4 = (levels.r1 + levels.r2) / 2.0;
      
      add_pivot(day_start, levels);
      m_initialized = true;
      PrintFormat("PivotChannel: Stored pivot key=%s, PP=%.5f", TimeToString(day_start), levels.pp);
   }

   virtual void handle_tick(const MqlTick &tick) override {}

   /**
    * get_levels_for_time
    * Returns pivot levels for the day containing the given time.
    * Finds the most recent daily bar BEFORE the target day.
    * This handles weekend gaps (Fri→Mon) correctly.
    */
   bool get_levels_for_time(datetime time, PivotLevels &out_levels)
   {
      datetime day_start = time - (time % PeriodSeconds(PERIOD_D1));
      
      // Find the most recent entry strictly before day_start
      datetime best_time = 0;
      int best_idx = -1;
      for(int i = 0; i < m_history_count; i++)
      {
         if(m_history[i].day_time < day_start && m_history[i].day_time > best_time)
         {
            best_time = m_history[i].day_time;
            best_idx = i;
         }
      }
      
      if(best_idx >= 0)
      {
         out_levels = m_history[best_idx].levels;
         return true;
      }
      return false;
   }

   // --- Properties ---
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return 0; }
   virtual string    name() const override { return "PivotChannel"; }
};
