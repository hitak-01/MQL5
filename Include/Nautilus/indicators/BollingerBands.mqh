//+------------------------------------------------------------------+
//|                                              BollingerBands.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"
#include "SMA.mqh"

/**
 * Bollinger Bands implementation.
 * Ported from Nautilus Trader volatility.pyx.
 */
class CBollingerBands : public CIndicator
{
private:
   int               m_period;
   double            m_k;
   CSMA              *m_ma;
   double            m_prices[];
   int               m_idx;
   int               m_count;
   
   double            m_upper;
   double            m_middle;
   double            m_lower;
   
   bool              m_has_inputs;
   bool              m_initialized;

public:
   /**
    * Constructor.
    */
   CBollingerBands(int period, double k)
   {
      m_period = period;
      m_k = k;
      m_ma = new CSMA(period);
      ArrayResize(m_prices, m_period);
      reset();
   }

   /**
    * Destructor.
    */
   ~CBollingerBands()
   {
      if(CheckPointer(m_ma) == POINTER_DYNAMIC) delete m_ma;
   }

   /**
    * Reset the indicator state.
    */
   virtual void      reset() override
   {
      m_ma.reset();
      for(int i = 0; i < m_period; i++) m_prices[i] = 0.0;
      m_idx = 0;
      m_count = 0;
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

   virtual void      handle_tick(const MqlTick &tick) override
   {
      if(tick.flags & (TICK_FLAG_BID | TICK_FLAG_ASK)) {
         if(tick.bid > 0 && tick.ask > 0) update_raw(tick.ask, tick.bid, (tick.ask + tick.bid) / 2.0);
      }
      if(tick.flags & TICK_FLAG_LAST) {
         if(tick.last > 0) update_raw(tick.last, tick.last, tick.last);
      }
   }

   /**
    * Update the indicator with raw values.
    */
   void              update_raw(double high, double low, double close)
   {
      m_has_inputs = true;
      double typical = (high + low + close) / 3.0;
      
      m_ma.update_raw(typical);
      m_prices[m_idx] = typical;
      m_idx = (m_idx + 1) % m_period;
      
      if(m_count < m_period) m_count++;
      
      if(m_count == m_period)
      {
         m_initialized = true;
         
         double mean = m_ma.value();
         double sum_sq_diff = 0.0;
         for(int i = 0; i < m_period; i++)
         {
            double diff = m_prices[i] - mean;
            sum_sq_diff += diff * diff;
         }
         
         double std = MathSqrt(sum_sq_diff / m_period);
         
         m_upper = mean + (m_k * std);
         m_middle = mean;
         m_lower = mean - (m_k * std);
      }
   }

   /**
    * Properties.
    */
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_middle; }
   virtual string    name() const override { return "BollingerBands"; }
   
   double            upper() const { return m_upper; }
   double            middle() const { return m_middle; }
   double            lower() const { return m_lower; }
};
