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
      if(m_history_count < PIVOT_MAX_HISTORY)
      {
         m_history[m_history_count].day_time = day_time;
         m_history[m_history_count].levels = levels;
         m_history_count++;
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
    * When receiving a DAILY bar, calculate pivot levels for the NEXT day.
    */
   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;
      
      // Calculate the day this bar represents
      datetime bar_time = (datetime)(bar.ts_event / 1000000000LL);
      datetime day_start = bar_time - (bar_time % PeriodSeconds(PERIOD_D1));
      
      // This bar's data will be used for NEXT day's pivots
      datetime next_day_start = day_start + PeriodSeconds(PERIOD_D1);
      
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
      
      add_pivot(next_day_start, levels);
      m_initialized = true;
   }

   virtual void handle_tick(const MqlTick &tick) override {}

   /**
    * get_levels_for_time
    * Returns pivot levels for the day containing the given time.
    * Data must be populated via handle_bar (from request_bars).
    */
   bool get_levels_for_time(datetime time, PivotLevels &out_levels)
   {
      datetime day_start = time - (time % PeriodSeconds(PERIOD_D1));
      
      for(int i = 0; i < m_history_count; i++)
      {
         if(m_history[i].day_time == day_start)
         {
            out_levels = m_history[i].levels;
            return true;
         }
      }
      return false;
   }

   // --- Properties ---
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return 0; }
   virtual string    name() const override { return "PivotChannel"; }
};
