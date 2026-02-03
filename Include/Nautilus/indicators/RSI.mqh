//+------------------------------------------------------------------+
//|                                                          RSI.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"
#include "EMA.mqh"

/**
 * Relative Strength Index (RSI) implementation.
 * Mirrored from C++ rsi.hpp / Nautilus momentum.pyx.
 * Note: Uses Nautilus scale (0.0 - 1.0).
 */
class CRSI : public CIndicator
{
private:
   int               m_period;
   double            m_value;
   double            m_last_price;
   bool              m_has_inputs;
   bool              m_initialized;
   CEMA*             m_average_gain;
   CEMA*             m_average_loss;

public:
   /**
    * Constructor.
    */
   CRSI(int period)
   {
      m_period = period;
      m_average_gain = new CEMA(period);
      m_average_loss = new CEMA(period);
      reset();
   }

   /**
    * Destructor.
    */
   ~CRSI()
   {
      if(CheckPointer(m_average_gain) == POINTER_DYNAMIC) delete m_average_gain;
      if(CheckPointer(m_average_loss) == POINTER_DYNAMIC) delete m_average_loss;
   }

   /**
    * Reset state.
    */
   virtual void      reset() override
   {
      m_average_gain.reset();
      m_average_loss.reset();
      m_last_price = 0.0;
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
      if(!m_has_inputs)
      {
         m_last_price = price;
         m_has_inputs = true;
         return;
      }

      double gain = price - m_last_price;
      
      if(gain > 0)
      {
         m_average_gain.update_raw(gain);
         m_average_loss.update_raw(0.0);
      }
      else if(gain < 0)
      {
         m_average_loss.update_raw(-gain);
         m_average_gain.update_raw(0.0);
      }
      else
      {
         m_average_gain.update_raw(0.0);
         m_average_loss.update_raw(0.0);
      }

      if(!m_initialized && m_average_gain.initialized() && m_average_loss.initialized())
      {
         m_initialized = true;
      }

      if(m_average_loss.value() == 0)
      {
         m_value = 1.0;
      }
      else
      {
         double rs = m_average_gain.value() / m_average_loss.value();
         m_value = 1.0 - (1.0 / (1.0 + rs));
      }

      m_last_price = price;
   }

   /**
    * Nautilus Trader Parity Properties.
    */
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_value; }
   virtual string    name() const override { return "RSI"; }
};
//+------------------------------------------------------------------+
