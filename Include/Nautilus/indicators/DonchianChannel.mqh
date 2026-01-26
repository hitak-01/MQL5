//+------------------------------------------------------------------+
//|                                             DonchianChannel.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * Donchian Channel implementation.
 * Ported from Nautilus Trader volatility.pyx.
 */
class CDonchianChannel : public CIndicator
{
private:
   int               m_period;
   double            m_upper_prices[];
   double            m_lower_prices[];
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
   CDonchianChannel(int period)
   {
      m_period = period;
      ArrayResize(m_upper_prices, m_period);
      ArrayResize(m_lower_prices, m_period);
      reset();
   }

   /**
    * Destructor.
    */
   ~CDonchianChannel() {}

   /**
    * Reset the indicator state.
    */
   virtual void      reset() override
   {
      for(int i = 0; i < m_period; i++)
      {
         m_upper_prices[i] = 0.0;
         m_lower_prices[i] = 0.0;
      }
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
      update_raw(bar.high, bar.low);
   }

   virtual void      handle_quote_tick(const MqlTick &tick) override
   {
      double ask = tick.ask;
      double bid = tick.bid;
      if(ask > 0 && bid > 0) update_raw(ask, bid);
   }

   virtual void      handle_trade_tick(const MqlTick &tick) override
   {
      if(tick.last > 0) update_raw(tick.last, tick.last);
   }

   /**
    * Update the indicator with raw values.
    */
   void              update_raw(double high, double low)
   {
      m_has_inputs = true;
      
      m_upper_prices[m_idx] = high;
      m_lower_prices[m_idx] = low;
      m_idx = (m_idx + 1) % m_period;
      
      if(m_count < m_period) m_count++;
      
      if(m_count == m_period)
      {
         m_initialized = true;
         
         double max_h = m_upper_prices[0];
         double min_l = m_lower_prices[0];
         
         for(int i = 1; i < m_period; i++)
         {
            if(m_upper_prices[i] > max_h) max_h = m_upper_prices[i];
            if(m_lower_prices[i] < min_l) min_l = m_lower_prices[i];
         }
         
         m_upper = max_h;
         m_lower = min_l;
         m_middle = (m_upper + m_lower) / 2.0;
      }
   }

   /**
    * Properties.
    */
   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_middle; }
   virtual string    name() const override { return "DonchianChannel"; }
   
   double            upper() const { return m_upper; }
   double            lower() const { return m_lower; }
   double            middle() const { return m_middle; }
};
