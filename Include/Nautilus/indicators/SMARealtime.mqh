//+------------------------------------------------------------------+
//|                                                   SMARealtime.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * CSMARealtime
 * A Simple Moving Average that supports real-time modification via ticks
 * WITHOUT corrupting the historical bar window.
 * 
 * Logic:
 * - handle_bar: Officially advances the sliding window.
 * - handle_quote_tick: Temporarily updates the current value using tick data.
 */
class CSMARealtime : public CIndicator
{
private:
   int               m_period;
   double            m_window[];
   int               m_idx;      // Points to the NEXT slot to be replaced (oldest data)
   int               m_count;    // Number of confirmed bars
   double            m_sum;      // Sum of confirmed bars in the window
   double            m_value;    // The visible average (can be real-time/temporary)
   bool              m_has_inputs;
   bool              m_initialized;

public:
   CSMARealtime(int period)
   {
      m_period = period;
      ArrayResize(m_window, m_period);
      reset();
   }

   ~CSMARealtime() {}

   virtual void reset() override
   {
      for(int i = 0; i < ArraySize(m_window); i++) m_window[i] = 0.0;
      m_idx = 0;
      m_count = 0;
      m_sum = 0.0;
      m_value = 0.0;
      m_has_inputs = false;
      m_initialized = false;
   }

   /**
    * Official Update (Confirmed Bar)
    * This advances the sliding window permanently.
    */
   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;

      if(m_count < m_period)
      {
         m_sum += bar.close;
         m_window[m_idx] = bar.close;
         m_idx = (m_idx + 1) % m_period;
         m_count++;
         m_value = m_sum / m_count;

         if(m_count == m_period)
            m_initialized = true;
      }
      else
      {
         // Remove oldest, add newest
         m_sum -= m_window[m_idx];
         m_sum += bar.close;
         m_window[m_idx] = bar.close;
         m_idx = (m_idx + 1) % m_period;
         m_value = m_sum / m_period;
      }
   }

   /**
    * Temporary Update (Tick Modify)
    * This modifies the 'value' without changing the window or sum.
    */
   virtual void handle_quote_tick(const MqlTick &tick) override
   {
      // Extract price (Mid if available, otherwise Bid)
      double price = (tick.bid > 0 && tick.ask > 0) ? (tick.bid + tick.ask) / 2.0 : tick.bid;
      if(price <= 0) return;

      if(m_count < m_period)
      {
         // Temporary average including the current building bar (as a tick)
         m_value = (m_sum + price) / (m_count + 1);
      }
      else
      {
         // Temporary average: Subtract current slot (oldest) and add current tick
         // but do NOT modify m_sum or m_window!
         double temp_sum = m_sum - m_window[m_idx] + price;
         m_value = temp_sum / m_period;
      }
      m_has_inputs = true;
   }

   virtual void handle_trade_tick(const MqlTick &tick) override
   {
      if(tick.last <= 0) return;
      
      if(m_count < m_period)
      {
         m_value = (m_sum + tick.last) / (m_count + 1);
      }
      else
      {
         double temp_sum = m_sum - m_window[m_idx] + tick.last;
         m_value = temp_sum / m_period;
      }
      m_has_inputs = true;
   }

   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_value; }
   virtual string    name() const override { return "SMA_Realtime"; }
};
//+------------------------------------------------------------------+
