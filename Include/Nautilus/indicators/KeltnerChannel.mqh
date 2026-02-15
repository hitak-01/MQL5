//+------------------------------------------------------------------+
//|                                              KeltnerChannel.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * CKeltnerChannel
 * Keltner Channel implementation (Confirmed Bars Only).
 * Middle: Configurable Smoothing (Default EMA) of Typical Price (High+Low+Close)/3.0
 * Range: ATR (True Range) or Average Range (High-Low)
 * Upper: Middle + (Multiplier * Range)
 * Lower: Middle - (Multiplier * Range)
 */
class CKeltnerChannel : public CIndicator
{
private:
   int               m_period;
   double            m_multiplier;
   ENUM_MA_METHOD    m_ma_method;
   bool              m_use_atr;
   
   // Internal state
   double            m_ma_middle;
   double            m_prev_close;
   double            m_range_ma_sum; 
   
   // Ring Buffer for Range (TR or High-Low)
   double            m_range_window[];
   int               m_range_idx;
   
   // Ring Buffer for Middle MA if it's SMA
   double            m_middle_window[];
   int               m_middle_idx;
   double            m_middle_sum;
   
   int               m_count;
   bool              m_initialized;
   bool              m_has_inputs;
   
   // Output values
   double            m_middle_val;
   double            m_upper_val;
   double            m_lower_val;

   double calculate_range(const Bar &bar)
   {
      if (m_use_atr)
      {
         if (m_count == 0) return bar.high - bar.low;
         double tr1 = bar.high - bar.low;
         double tr2 = MathAbs(bar.high - m_prev_close);
         double tr3 = MathAbs(bar.low - m_prev_close);
         return MathMax(tr1, MathMax(tr2, tr3));
      }
      else
      {
         return bar.high - bar.low;
      }
   }

public:
   CKeltnerChannel(int period, double multiplier, ENUM_MA_METHOD method = MODE_EMA, bool use_atr = true) 
      : m_period(period), m_multiplier(multiplier), m_ma_method(method), m_use_atr(use_atr),
        m_ma_middle(0), m_prev_close(0), m_range_ma_sum(0),
        m_range_idx(0), m_middle_idx(0), m_middle_sum(0), m_count(0), m_initialized(false), m_has_inputs(false)
   {
      ArrayResize(m_range_window, m_period);
      ArrayResize(m_middle_window, m_period);
      reset();
   }

   virtual void reset() override
   {
      ArrayFill(m_range_window, 0, m_period, 0.0);
      ArrayFill(m_middle_window, 0, m_period, 0.0);
      m_range_idx = 0;
      m_middle_idx = 0;
      m_middle_sum = 0;
      m_count = 0;
      m_ma_middle = 0;
      m_prev_close = 0;
      m_range_ma_sum = 0;
      m_initialized = false;
      m_has_inputs = false;
      m_middle_val = 0;
      m_upper_val = 0;
      m_lower_val = 0;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;
      double typical = (bar.high + bar.low + bar.close) / 3.0;
      double range_val = calculate_range(bar);
      
      // Update Middle MA
      if (m_ma_method == MODE_SMA)
      {
         m_middle_sum -= m_middle_window[m_middle_idx];
         m_middle_window[m_middle_idx] = typical;
         m_middle_sum += typical;
         m_middle_idx = (m_middle_idx + 1) % m_period;
         m_ma_middle = m_middle_sum / (m_count < m_period ? m_count + 1 : m_period);
      }
      else // MODE_EMA
      {
         double alpha = 2.0 / (m_period + 1.0);
         if (m_count == 0)
            m_ma_middle = typical;
         else
            m_ma_middle = (typical - m_ma_middle) * alpha + m_ma_middle;
      }
      
      // Update Range MA
      m_range_ma_sum -= m_range_window[m_range_idx];
      m_range_window[m_range_idx] = range_val;
      m_range_ma_sum += range_val;
      m_range_idx = (m_range_idx + 1) % m_period;
      
      if (m_count < m_period) m_count++;
      
      m_prev_close = bar.close;
      
      if (m_count >= m_period)
      {
         m_initialized = true;
         m_middle_val = m_ma_middle;
         double avg_range = m_range_ma_sum / m_period;
         m_upper_val = m_middle_val + (m_multiplier * avg_range);
         m_lower_val = m_middle_val - (m_multiplier * avg_range);
      }
   }

   virtual void handle_tick(const MqlTick &tick) override {}

   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_middle_val; }
   virtual string    name() const override { return "KeltnerChannel"; }
   
   double upper() const { return m_upper_val; }
   double middle() const { return m_middle_val; }
   double lower() const { return m_lower_val; }
};
