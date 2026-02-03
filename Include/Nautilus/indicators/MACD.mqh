//+------------------------------------------------------------------+
//|                                                         MACD.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"
#include "EMA.mqh"

/**
 * Moving Average Convergence Divergence (MACD) implementation.
 * Mirrored from C++ macd.hpp / Nautilus trend.pyx.
 */
class CMACD : public CIndicator
{
private:
   int               m_fast_period;
   int               m_slow_period;
   double            m_value;
   bool              m_has_inputs;
   bool              m_initialized;
   CEMA*             m_fast_ma;
   CEMA*             m_slow_ma;

public:
   /**
    * Constructor.
    */
   CMACD(int fast_period, int slow_period)
   {
      m_fast_period = fast_period;
      m_slow_period = slow_period;
      m_fast_ma = new CEMA(fast_period);
      m_slow_ma = new CEMA(slow_period);
      reset();
   }

   /**
    * Destructor.
    */
   ~CMACD()
   {
      if(CheckPointer(m_fast_ma) == POINTER_DYNAMIC) delete m_fast_ma;
      if(CheckPointer(m_slow_ma) == POINTER_DYNAMIC) delete m_slow_ma;
   }

   /**
    * Reset state.
    */
   virtual void      reset() override
   {
      m_fast_ma.reset();
      m_slow_ma.reset();
      m_value = 0.0;
      m_has_inputs = false;
      m_initialized = false;
   }

   /**
    * Handlers (Nautilus Trader Parity).
    */
   virtual void      handle_bar(const Bar &bar) override
   {
      m_fast_ma.handle_bar(bar);
      m_slow_ma.handle_bar(bar);
      _calculate();
   }

   virtual void      handle_quote_tick(const MqlTick &tick) override
   {
      m_fast_ma.handle_quote_tick(tick);
      m_slow_ma.handle_quote_tick(tick);
      _calculate();
   }

   virtual void      handle_trade_tick(const MqlTick &tick) override
   {
      m_fast_ma.handle_trade_tick(tick);
      m_slow_ma.handle_trade_tick(tick);
      _calculate();
   }

private:
   void              _calculate()
   {
      m_value = m_fast_ma.value() - m_slow_ma.value();

      if(!m_initialized && m_fast_ma.initialized() && m_slow_ma.initialized())
      {
         m_initialized = true;
      }
      m_has_inputs = true;
   }

public:
   /**
    * Nautilus Trader Parity Properties.
    */
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_value; }
   virtual string    name() const override { return "MACD"; }
};
//+------------------------------------------------------------------+
