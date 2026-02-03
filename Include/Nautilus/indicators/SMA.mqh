//+------------------------------------------------------------------+
//|                                                          SMA.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * Simple Moving Average (SMA) implementation.
 * Mirrored from C++ SMA.hpp.
 */
class CSMA : public CIndicator
{
private:
   int               m_period;
   double            m_window[];
   int               m_idx;
   int               m_count;
   double            m_sum;
   double            m_value;
   bool              m_has_inputs;
   bool              m_initialized;

public:
   /**
    * Constructor.
    */
   CSMA(int period)
   {
      m_period = period;
      ArrayResize(m_window, m_period);
      reset();
   }

   /**
    * Destructor.
    */
   ~CSMA() {}

   /**
    * Reset the indicator state.
    */
   virtual void      reset() override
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
    * Handlers (Nautilus Trader Parity).
    */
   virtual void      handle_bar(const Bar &bar) override
   {
      update_raw(bar.close);
   }

   virtual void      handle_quote_tick(const MqlTick &tick) override
   {
      // Default to Mid if both Bid/Ask present, or Bid
      double price = (tick.bid > 0 && tick.ask > 0) ? (tick.bid + tick.ask) / 2.0 : tick.bid;
      if(price > 0) update_raw(price);
   }

   virtual void      handle_trade_tick(const MqlTick &tick) override
   {
      if(tick.last > 0) update_raw(tick.last);
   }

   /**
    * Update the indicator with a raw value.
    */
   void              update_raw(double price)
   {
      m_has_inputs = true;

      if(m_count < m_period)
      {
         m_count++;
         m_sum += price;
         m_window[m_idx] = price;
         m_idx = (m_idx + 1) % m_period;
         m_value = m_sum / m_count;

         if(m_count == m_period)
         {
            m_initialized = true;
         }
      }
      else
      {
         m_sum -= m_window[m_idx];
         m_sum += price;
         m_window[m_idx] = price;
         m_idx = (m_idx + 1) % m_period;
         m_value = m_sum / m_period;
      }
   }

   /**
    * Nautilus Trader Parity Properties.
    */
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_value; }
   virtual string    name() const override { return "SMA"; }
};
//+------------------------------------------------------------------+
