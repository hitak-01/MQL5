//+------------------------------------------------------------------+
//|                                                          ATR.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"
#include "SMA.mqh"

/**
 * Average True Range (ATR) implementation.
 * Ported from Nautilus Trader volatility.pyx.
 */
class CATR : public CIndicator
{
private:
   int               m_period;
   CSMA              *m_ma;
   double            m_previous_close;
   bool              m_use_previous;
   double            m_value_floor;
   bool              m_has_inputs;
   bool              m_initialized;

public:
   /**
    * Constructor.
    */
   CATR(int period, bool use_previous = true, double value_floor = 0.0)
   {
      m_period = period;
      m_use_previous = use_previous;
      m_value_floor = value_floor;
      m_ma = new CSMA(period);
      reset();
   }

   /**
    * Destructor.
    */
   ~CATR()
   {
      if(CheckPointer(m_ma) == POINTER_DYNAMIC) delete m_ma;
   }

   /**
    * Reset the indicator state.
    */
   virtual void      reset() override
   {
      m_ma.reset();
      m_previous_close = 0.0;
      m_has_inputs = false;
      m_initialized = false;
   }

   /**
    * Handlers.
    */
   virtual void      handle_bar(const Bar &bar) override
   {
      update_raw(bar.high, bar.low, bar.close);
   }

   virtual void      handle_quote_tick(const MqlTick &tick) override {}
   virtual void      handle_trade_tick(const MqlTick &tick) override {}

   /**
    * Update the indicator with raw values.
    */
   void              update_raw(double high, double low, double close)
   {
      double tr = 0.0;
      if(m_use_previous)
      {
         if(!m_has_inputs)
         {
            m_previous_close = close;
            tr = high - low;
         }
         else
         {
            double high_max = (high > m_previous_close) ? high : m_previous_close;
            double low_min = (low < m_previous_close) ? low : m_previous_close;
            tr = high_max - low_min;
         }
         m_previous_close = close;
      }
      else
      {
         tr = high - low;
      }

      m_ma.update_raw(tr);
      m_has_inputs = true;
      
      if(m_ma.initialized())
      {
         m_initialized = true;
      }
   }

   /**
    * Nautilus Trader Parity Properties.
    */
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override 
   { 
      double val = m_ma.value();
      return (val < m_value_floor) ? m_value_floor : val;
   }
   virtual string    name() const override { return "ATR"; }
};
