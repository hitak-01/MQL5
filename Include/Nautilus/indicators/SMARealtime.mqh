//+------------------------------------------------------------------+
//|                                                 SMARealtime.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * CSMARealtime - Simple Moving Average with realtime preview
 * 
 * Key distinction:
 * - value() returns the CONFIRMED SMA (based on finalized bars only)
 * - realtime_value() returns preview with current tick (for live display on Bar[0])
 */
class CSMARealtime : public CIndicator
{
private:
   int               m_period;
   double            m_window[];      // Circular buffer for confirmed closes
   int               m_idx;           // Current position in circular buffer
   int               m_count;         // Number of bars received
   double            m_sum;           // Running sum of confirmed closes
   
   double            m_confirmed_value;  // SMA based on confirmed bars only
   double            m_realtime_value;   // Preview including current tick
   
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
      m_confirmed_value = 0.0;
      m_realtime_value = 0.0;
      m_has_inputs = false; 
      m_initialized = false;
   }

   /**
    * Handle confirmed bar - updates the CONFIRMED SMA value
    */
   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;
      
      if(m_count < m_period)
      {
         // Filling up the window
         m_sum += bar.close;
         m_window[m_idx] = bar.close;
         m_idx = (m_idx + 1) % m_period;
         m_count++;
         m_confirmed_value = m_sum / m_count;
         
         if(m_count == m_period) 
            m_initialized = true;
      }
      else
      {
         // Window is full - roll forward
         m_sum -= m_window[m_idx];  // Remove oldest
         m_sum += bar.close;        // Add newest
         m_window[m_idx] = bar.close;
         m_idx = (m_idx + 1) % m_period;
         m_confirmed_value = m_sum / m_period;
      }
      
      // Realtime value equals confirmed value at bar confirmation
      m_realtime_value = m_confirmed_value;
   }

   /**
    * Handle quote tick - updates REALTIME preview only (does not affect confirmed value)
    */
   virtual void handle_quote_tick(const MqlTick &tick) override
   {
      double price = (tick.bid > 0 && tick.ask > 0) ? (tick.bid + tick.ask) / 2.0 : tick.bid;
      if(price <= 0) return;
      
      m_has_inputs = true;
      
      // Calculate preview: what would SMA be if current price becomes close?
      if(m_count < m_period)
      {
         m_realtime_value = (m_sum + price) / (m_count + 1);
      }
      else
      {
         // Replace oldest value with current price temporarily
         double temp_sum = m_sum - m_window[m_idx] + price;
         m_realtime_value = temp_sum / m_period;
      }
   }

   /**
    * Handle trade tick - same as quote tick but uses last price
    */
   virtual void handle_trade_tick(const MqlTick &tick) override
   {
      if(tick.last <= 0) return;
      
      m_has_inputs = true;
      
      if(m_count < m_period)
         m_realtime_value = (m_sum + tick.last) / (m_count + 1);
      else
         m_realtime_value = (m_sum - m_window[m_idx] + tick.last) / m_period;
   }

   // --- Accessors ---
   
   /** Returns CONFIRMED SMA value (based on finalized bars only) */
   virtual double value() const override { return m_confirmed_value; }
   
   /** Returns REALTIME preview SMA (includes current tick) */
   double realtime_value() const { return m_realtime_value; }
   
   virtual bool has_inputs() const override { return m_has_inputs; }
   virtual bool initialized() const override { return m_initialized; }
   virtual string name() const override { return "SMA_Realtime"; }
   
   /** Number of bars processed */
   int count() const { return m_count; }
};
