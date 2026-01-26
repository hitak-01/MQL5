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
 */
class CSMARealtime : public CIndicator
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
   CSMARealtime(int period)
   {
      m_period = period;
      m_idx = 0; m_count = 0; m_sum = 0.0; m_value = 0.0;
      m_has_inputs = false; m_initialized = false;
      ArrayResize(m_window, m_period);
      reset();
   }

   ~CSMARealtime() {}

   virtual void reset() override
   {
      for(int i = 0; i < ArraySize(m_window); i++) m_window[i] = 0.0;
      m_idx = 0; m_count = 0; m_sum = 0.0; m_value = 0.0;
      m_has_inputs = false; m_initialized = false;
   }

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
         if(m_count == m_period) m_initialized = true;
      }
      else
      {
         m_sum -= m_window[m_idx];
         m_sum += bar.close;
         m_window[m_idx] = bar.close;
         m_idx = (m_idx + 1) % m_period;
         m_value = m_sum / m_period;
      }
      PrintFormat("SMARealtime: handle_bar Confirmed SMA=%.5f (count=%d)", m_value, m_count);
   }

   virtual void handle_quote_tick(const MqlTick &tick) override
   {
      double price = (tick.bid > 0 && tick.ask > 0) ? (tick.bid + tick.ask) / 2.0 : tick.bid;
      if(price <= 0) return;

      if(m_count < m_period) {
         m_value = (m_sum + price) / (m_count + 1);
      } else {
         double temp_sum = m_sum - m_window[m_idx] + price;
         m_value = temp_sum / m_period;
      }
      PrintFormat("SMARealtime: handle_tick Value=%.5f (price=%.5f)", m_value, price);
      m_has_inputs = true;
   }

   virtual void handle_trade_tick(const MqlTick &tick) override
   {
      if(tick.last <= 0) return;
      if(m_count < m_period) m_value = (m_sum + tick.last) / (m_count + 1);
      else m_value = (m_sum - m_window[m_idx] + tick.last) / m_period;
      m_has_inputs = true;
   }

   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_value; }
   virtual string    name() const override { return "SMA_Realtime"; }
};
