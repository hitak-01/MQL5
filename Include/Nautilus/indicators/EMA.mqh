//+------------------------------------------------------------------+
//|                                                          EMA.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * Exponential Moving Average (EMA) implementation.
 * Mirrored from C++ EMA.hpp.
 */
class CEMA : public CIndicator
{
private:
   int               m_period;
   double            m_alpha;
   double            m_value;
   int               m_count;
   bool              m_has_inputs;
   bool              m_initialized;

public:
   /**
    * Constructor.
    */
   CEMA(int period)
   {
      m_period = period;
      m_alpha = 2.0 / (period + 1.0);
      reset();
   }

   /**
    * Destructor.
    */
   ~CEMA() {}

   /**
    * Reset the indicator state.
    */
   virtual void      reset() override
   {
      m_value = 0.0;
      m_count = 0;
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

   virtual void      handle_tick(const MqlTick &tick) override
   {
      if(tick.flags & (TICK_FLAG_BID | TICK_FLAG_ASK)) {
         double price = (tick.bid > 0 && tick.ask > 0) ? (tick.bid + tick.ask) / 2.0 : tick.bid;
         if(price > 0) update_raw(price);
      }
      if(tick.flags & TICK_FLAG_LAST) {
         if(tick.last > 0) update_raw(tick.last);
      }
   }

   /**
    * Update the indicator with a raw value.
    */
   void              update_raw(double price)
   {
      m_has_inputs = true;
      
      if(m_count == 0)
      {
         m_value = price;
      }
      else
      {
         m_value = (price - m_value) * m_alpha + m_value;
      }

      m_count++;

      if(!m_initialized && m_count >= m_period)
      {
         m_initialized = true;
      }
   }

   /**
    * Nautilus Trader Parity Properties.
    */
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_value; }
   virtual string    name() const override { return "EMA"; }
};
//+------------------------------------------------------------------+
