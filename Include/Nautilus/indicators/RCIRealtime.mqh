//+------------------------------------------------------------------+
//|                                                   RCIRealtime.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * CRCIRealtime
 */
class CRCIRealtime : public CIndicator
{
private:
   int               m_period;
   double            m_window[];
   int               m_idx;
   int               m_count;
   double            m_value;
   double            m_prev_value;
   double            m_confirmed_rci;
   bool              m_initialized;
   bool              m_has_inputs;

   double calculate_rci(const double &prices[])
   {
      double price_ranks[];
      ArrayResize(price_ranks, m_period);
      for (int i = 0; i < m_period; i++) {
         double rank = 1.0; int ties = 0;
         for (int j = 0; j < m_period; j++) {
            if (i == j) continue;
            if (prices[i] < prices[j]) rank += 1.0;
            else if (prices[i] == prices[j]) ties++;
         }
         price_ranks[i] = rank + (double)ties * 0.5;
      }
      double d2_sum = 0;
      for (int i = 0; i < m_period; i++) {
         double time_rank = (double)(i + 1);
         double diff = price_ranks[i] - time_rank;
         d2_sum += diff * diff;
      }
      double n = (double)m_period;
      double divisor = n * (n * n - 1.0);
      if (divisor == 0) return 0;
      return (1.0 - (6.0 * d2_sum) / divisor) * 100.0;
   }

public:
   CRCIRealtime(int period)
   {
      m_period = period;
      m_idx = 0; m_count = 0; m_value = 0.0; m_prev_value = 0.0; 
      m_confirmed_rci = 0.0; m_initialized = false; m_has_inputs = false;
      ArrayResize(m_window, m_period);
      reset();
   }

   virtual void reset() override {
      ArrayFill(m_window, 0, m_period, 0.0);
      m_idx = 0; m_count = 0; m_value = 0.0; m_prev_value = 0.0; m_confirmed_rci = 0.0; m_initialized = false; m_has_inputs = false;
   }

   virtual void handle_bar(const Bar &bar) override {
      m_has_inputs = true;
      if (m_initialized) m_prev_value = m_confirmed_rci;
      m_window[m_idx] = bar.close;
      m_idx = (m_idx + 1) % m_period;
      if (m_count < m_period) m_count++;
      if (m_count == m_period) {
         m_initialized = true;
         double chrono[]; ArrayResize(chrono, m_period);
         for (int i = 0; i < m_period; i++) chrono[i] = m_window[(m_idx - 1 - i + m_period) % m_period];
         m_confirmed_rci = calculate_rci(chrono);
         m_value = m_confirmed_rci;
         if (m_prev_value == 0) m_prev_value = m_confirmed_rci;
         PrintFormat("RCIRealtime: handle_bar Confirmed RCI=%.2f (count=%d)", m_value, m_count);
      }
   }

   virtual void handle_quote_tick(const MqlTick &tick) override {
      double p = (tick.bid > 0 && tick.ask > 0) ? (tick.bid + tick.ask) / 2.0 : tick.bid;
      if (!m_initialized || p <= 0) return; 
      double temp[]; ArrayResize(temp, m_period);
      temp[0] = p;
      for (int i = 1; i < m_period; i++) temp[i] = m_window[(m_idx - i + m_period) % m_period];
      m_value = calculate_rci(temp);
      m_prev_value = m_confirmed_rci;
      m_has_inputs = true;
      PrintFormat("RCIRealtime: handle_tick Value=%.2f (price=%.5f)", m_value, p);
   }

   virtual void handle_trade_tick(const MqlTick &tick) override {
      if (tick.last > 0 && m_initialized) {
         double temp[]; ArrayResize(temp, m_period);
         temp[0] = tick.last;
         for (int i = 1; i < m_period; i++) temp[i] = m_window[(m_idx - i + m_period) % m_period];
         m_value = calculate_rci(temp);
         m_prev_value = m_confirmed_rci;
         m_has_inputs = true;
      }
   }

   int get_color_index() const { return (m_value >= m_prev_value) ? 0 : 1; }
   bool is_crossover_up() const { return (m_prev_value <= -80 && m_value > -80); }
   bool is_crossover_down() const { return (m_prev_value >= 80 && m_value < 80); }
   virtual bool has_inputs() const override { return m_has_inputs; }
   virtual bool initialized() const override { return m_initialized; }
   virtual double value() const override { return m_value; }
   virtual string name() const override { return "RCI_Realtime"; }
};
