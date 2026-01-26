//+------------------------------------------------------------------+
//|                                              KeltnerChannel.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"
#include "EMA.mqh"
#include "ATR.mqh"

/**
 * Keltner Channel implementation.
 * Ported from Nautilus Trader volatility.pyx.
 */
class CKeltnerChannel : public CIndicator
{
private:
   int               m_period;
   double            m_k_multiplier;
   CEMA              *m_ma; // Middle band EMA in Nautilus.
   CATR              *m_atr;
   
   double            m_upper;
   double            m_middle;
   double            m_lower;
   
   bool              m_has_inputs;
   bool              m_initialized;

public:
   /**
    * Constructor.
    */
   CKeltnerChannel(int period, double k_multiplier)
   {
      m_period = period;
      m_k_multiplier = k_multiplier;
      // In Nautilus, KC traditionally uses EMA for middle.
      m_ma = new CEMA(period); 
      m_atr = new CATR(period);
      reset();
   }

   /**
    * Destructor.
    */
   ~CKeltnerChannel()
   {
      if(CheckPointer(m_ma) == POINTER_DYNAMIC) delete m_ma;
      if(CheckPointer(m_atr) == POINTER_DYNAMIC) delete m_atr;
   }

   /**
    * Reset the indicator state.
    */
   virtual void      reset() override
   {
      m_ma.reset();
      m_atr.reset();
      m_upper = 0.0;
      m_middle = 0.0;
      m_lower = 0.0;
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
      m_has_inputs = true;
      double typical = (high + low + close) / 3.0;
      
      m_ma.update_raw(typical);
      m_atr.update_raw(high, low, close);
      
      m_middle = m_ma.value();
      double atr_val = m_atr.value();
      
      m_upper = m_middle + (atr_val * m_k_multiplier);
      m_lower = m_middle - (atr_val * m_k_multiplier);
      
      if(m_ma.initialized() && m_atr.initialized())
      {
         m_initialized = true;
      }
   }

   /**
    * Properties.
    */
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_middle; }
   virtual string    name() const override { return "KeltnerChannel"; }
   
   double            upper() const { return m_upper; }
   double            middle() const { return m_middle; }
   double            lower() const { return m_lower; }
};
