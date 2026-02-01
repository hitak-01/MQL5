#ifndef __C_RCI_BAR_ONLY_MQH__
#define __C_RCI_BAR_ONLY_MQH__

#include "../core.mqh"
#include "Indicator.mqh"
#include "ZigZag/CSorceData.mqh"

/**
 * CRCIBarOnly
 * RCI calculation that only updates on finalized bars.
 */
class CRCIBarOnly : public CSorceData
{
private:
   int               m_period;
   double            m_window[];
   int               m_idx;
   int               m_count;
   double            m_value;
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
   CRCIBarOnly(int period)
   {
      m_period = period;
      m_idx = 0; m_count = 0; m_value = 0.0;
      m_initialized = false; m_has_inputs = false;
      ArrayResize(m_window, m_period);
      reset();
   }

   virtual int Calculate(const int rates_total,
                       const int prev_calculated,
                       const datetime &time[],
                       const double &open[],
                       const double &high[],
                       const double &low[],
                       const double &close[],
                       const long &tick_volume[],
                       const long &volume[],
                       const int &spread[],
                       double &BufferHigh[],
                       double &BufferLow[]
   ) {
      if(m_count < m_period) return(0);
      
      int start = (prev_calculated == 0) ? 0 : prev_calculated - 1;
      for(int i = start; i < rates_total; i++) {
         BufferHigh[i] = m_value; // In this simple version, we assume value is already calculated in handle_bar
         BufferLow[i] = m_value;
      }
      return(rates_total);
   }

   virtual int Calculate(const int rates_total,
                         const int prev_calculated,
                         double &BufferHigh[],
                         double &BufferLow[]
   ) override {
      int start = (prev_calculated == 0) ? 0 : prev_calculated - 1;
      for(int i = start; i < rates_total; i++) {
         BufferHigh[i] = m_value;
         BufferLow[i] = m_value;
      }
      return(rates_total);
   }

   // No-op for ticks to ensure it only updates on bars
   virtual void handle_tick(const MqlTick &tick) override {}

   virtual bool has_inputs() const override { return m_has_inputs; }
   virtual bool initialized() const override { return m_initialized; }
   virtual double value() const override { return m_initialized ? m_value : 0.0; }
   virtual string name() const override { return "RCI_BarOnly"; }
};

#endif
