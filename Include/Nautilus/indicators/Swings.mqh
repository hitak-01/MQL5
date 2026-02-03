//+------------------------------------------------------------------+
//|                                                        Swings.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * Swings indicator implementation.
 * Ported from Nautilus Trader trend.pyx.
 */
class CSwings : public CIndicator
{
private:
   int               m_period;
   double            m_high_inputs[];
   double            m_low_inputs[];
   int               m_idx;
   int               m_count;
   
   int               m_direction;
   bool              m_changed;
   datetime          m_high_datetime;
   datetime          m_low_datetime;
   double            m_high_price;
   double            m_low_price;
   double            m_length;
   int               m_duration;
   int               m_since_high;
   int               m_since_low;
   
   bool              m_has_inputs;
   bool              m_initialized;

public:
   /**
    * Constructor.
    */
   CSwings(int period)
   {
      m_period = period;
      ArrayResize(m_high_inputs, m_period);
      ArrayResize(m_low_inputs, m_period);
      reset();
   }

   /**
    * Destructor.
    */
   ~CSwings() {}

   /**
    * Reset the indicator state.
    */
   virtual void      reset() override
   {
      for(int i = 0; i < m_period; i++)
      {
         m_high_inputs[i] = 0.0;
         m_low_inputs[i] = 0.0;
      }
      m_idx = 0;
      m_count = 0;
      m_direction = 0;
      m_changed = false;
      m_high_datetime = 0;
      m_low_datetime = 0;
      m_high_price = 0.0;
      m_low_price = 0.0;
      m_length = 0.0;
      m_duration = 0;
      m_since_high = 0;
      m_since_low = 0;
      m_has_inputs = false;
      m_initialized = false;
   }

   /**
    * Handlers.
    */
   virtual void      handle_bar(const Bar &bar) override
   {
      update_raw(bar.high, bar.low, (datetime)bar.ts_init);
   }

   virtual void      handle_quote_tick(const MqlTick &tick) override {}
   virtual void      handle_trade_tick(const MqlTick &tick) override {}

   /**
    * Update the indicator with raw values.
    */
   void              update_raw(double high, double low, datetime timestamp)
   {
      m_has_inputs = true;
      
      m_high_inputs[m_idx] = high;
      m_low_inputs[m_idx] = low;
      m_idx = (m_idx + 1) % m_period;
      
      if(m_count < m_period) m_count++;
      
      // Calculate max high and min low in window
      double max_h = m_high_inputs[0];
      double min_l = m_low_inputs[0];
      for(int i = 1; i < m_count; i++)
      {
         if(m_high_inputs[i] > max_h) max_h = m_high_inputs[i];
         if(m_low_inputs[i] < min_l) min_l = m_low_inputs[i];
      }
      
      bool is_swing_high = (high >= max_h && low >= min_l);
      bool is_swing_low = (low <= min_l && high <= max_h);
      
      m_changed = false;
      
      if(is_swing_high && !is_swing_low)
      {
         if(m_direction == -1) m_changed = true;
         m_high_price = high;
         m_high_datetime = timestamp;
         m_direction = 1;
         m_since_high = 0;
         m_since_low++;
      }
      else if(is_swing_low && !is_swing_high)
      {
         if(m_direction == 1) m_changed = true;
         m_low_price = low;
         m_low_datetime = timestamp;
         m_direction = -1;
         m_since_low = 0;
         m_since_high++;
      }
      else
      {
         m_since_high++;
         m_since_low++;
      }
      
      // Initialization logic
      if(!m_initialized)
      {
         if(m_high_price != 0.0 && m_low_price != 0.0)
         {
            m_initialized = true;
         }
      }
      
      if(m_initialized)
      {
         m_length = m_high_price - m_low_price;
         if(m_direction == 1) m_duration = m_since_low;
         else m_duration = m_since_high;
      }
   }

   /**
    * Properties.
    */
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return (double)m_direction; }
   virtual string    name() const override { return "Swings"; }
   
   int               direction() const { return m_direction; }
   bool              changed() const { return m_changed; }
   double            high_price() const { return m_high_price; }
   double            low_price() const { return m_low_price; }
   double            length() const { return m_length; }
   int               duration() const { return m_duration; }
};
