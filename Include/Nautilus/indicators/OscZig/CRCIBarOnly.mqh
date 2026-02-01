#ifndef __C_RCI_BAR_ONLY_MQH__
#define __C_RCI_BAR_ONLY_MQH__

#include "../../core.mqh"
#include "../Indicator.mqh"

/**
 * CRCIBarOnly
 * RCI calculation that only updates on finalized bars.
 * Inherits directly from CIndicator.
 */
class CRCIBarOnly : public CIndicator
{
private:
   int               m_period;
   double            m_window[];
   int               m_idx;
   int               m_count;
   double            m_value;
   bool              m_is_initialized;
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
   CRCIBarOnly(int period)
   {
      m_period = period;
      m_idx = 0; m_count = 0; m_value = 0.0;
      m_is_initialized = false; m_has_inputs = false;
      ArrayResize(m_window, m_period);
      reset();
   }

   virtual void reset() override {
      ArrayFill(m_window, 0, m_period, 0.0);
      m_idx = 0; m_count = 0; m_value = 0.0; m_is_initialized = false; m_has_inputs = false;
   }

   virtual void handle_bar(const Bar &bar) override {
      m_has_inputs = true;
      m_window[m_idx] = bar.close;
      m_idx = (m_idx + 1) % m_period;
      if (m_count < m_period) m_count++;
      
      if (m_count == m_period) {
         m_is_initialized = true;
         double chrono[]; ArrayResize(chrono, m_period);
         for (int i = 0; i < m_period; i++) chrono[i] = m_window[(m_idx - 1 - i + m_period) % m_period];
         m_value = calculate_rci(chrono);
      }
   }
   
   virtual void handle_tick(const MqlTick &tick) override {}

   virtual bool initialized() const override { return m_is_initialized; }
   virtual double value() const override { return m_value; }
   virtual string name() const override { return "RCI_BarOnly"; }
   virtual bool has_inputs() const override { return m_has_inputs; }
};

#endif
