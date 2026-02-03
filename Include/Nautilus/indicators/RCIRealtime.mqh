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
 * Rank Correlation Index (RCI) with Ring Buffer implementation.
 * Standard implementation using Spearman's rank correlation logic.
 */
class CRCIRealtime : public CIndicator
{
private:
   int               m_period;
   double            m_window[];    // Ring Buffer [Oldest...Newest]
   int               m_idx;         // Points to the next slot to overwrite (oldest)
   int               m_count;
   double            m_value;       // Current RCI
   double            m_prev_value;  // Previous RCI for trend/signal
   double            m_confirmed_rci; // Cached RCI of the last confirmed bar
   bool              m_initialized;
   bool              m_has_inputs;

   // Calculation Engine: Standard Spearman's Rank Correlation logic
   double calculate_rci(const double &prices[])
   {
      // 1. Assign ranks to prices (Highest Price = Rank 1)
      double price_ranks[];
      ArrayResize(price_ranks, m_period);
      
      for (int i = 0; i < m_period; i++)
      {
         double rank = 1.0;
         int ties = 0;
         for (int j = 0; j < m_period; j++)
         {
            if (i == j) continue;
            if (prices[i] < prices[j]) rank += 1.0;
            else if (prices[i] == prices[j]) ties++;
         }
         // Handle ties by taking the average of available ranks
         if (ties > 0)
         {
            // If there are ties, the rank is: current_rank + (ties)/2.0
            // Example: two values tied for 2nd and 3rd rank -> both get 2.5
            price_ranks[i] = rank + (double)ties * 0.5;
         }
         else
         {
            price_ranks[i] = rank;
         }
      }

      // 2. Sum of squared differences between price ranks and time ranks
      // Time rank: newest=1, oldest=m_period
      double d2_sum = 0;
      for (int i = 0; i < m_period; i++)
      {
         double time_rank = (double)(i + 1);
         double diff = price_ranks[i] - time_rank;
         d2_sum += diff * diff;
      }

      // 3. Final formula: RCI = (1 - (6 * sum_d2) / (n * (n^2 - 1))) * 100
      double n = (double)m_period;
      double divisor = n * (n * n - 1.0);
      if (divisor == 0) return 0;
      
      return (1.0 - (6.0 * d2_sum) / divisor) * 100.0;
   }

public:
   CRCIRealtime(int period) : m_period(period), m_idx(0), m_count(0), m_value(0.0), m_prev_value(0.0), m_confirmed_rci(0.0), m_initialized(false), m_has_inputs(false)
   {
      ArrayResize(m_window, m_period);
      reset();
   }

   virtual void reset() override
   {
      ArrayFill(m_window, 0, m_period, 0.0);
      m_idx = 0;
      m_count = 0;
      m_value = 0.0;
      m_prev_value = 0.0;
      m_confirmed_rci = 0.0;
      m_initialized = false;
      m_has_inputs = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;
      static int h_count = 0;
      if(h_count++ < 20 || h_count % 50 == 0) 
         PrintFormat("CRCIRealtime::handle_bar: bar_time=%s, close=%.2f, count=%d/%d", TimeToString((datetime)(bar.ts_event/1000000000)), bar.close, m_count, m_period);

      // Update confirmed history reference
      if (m_initialized) m_prev_value = m_confirmed_rci;

      // Add to Ring Buffer
      m_window[m_idx] = bar.close;
      m_idx = (m_idx + 1) % m_period;
      
      if (m_count < m_period) m_count++;
      
      if (m_count == m_period)
      {
         if(!m_initialized) PrintFormat("CRCIRealtime: INITIALIZED at count %d", m_count);
         m_initialized = true;
         // Extract chronological prices [Latest (idx-1) ... Oldest (idx)]
         double chrono[];
         ArrayResize(chrono, m_period);
         for (int i = 0; i < m_period; i++)
            chrono[i] = m_window[(m_idx - 1 - i + m_period) % m_period];
         
         m_confirmed_rci = calculate_rci(chrono);
         
         static int r_log_count = 0;
         if(r_log_count++ < 10 || r_log_count % 50 == 0)
            PrintFormat("CRCIRealtime: Calculated RCI = %.2f (count=%d)", m_confirmed_rci, m_count);

         m_value = m_confirmed_rci;
         if (m_prev_value == 0 && m_count == m_period) m_prev_value = m_confirmed_rci;
      }
   }

   virtual void handle_tick(const MqlTick &tick) override
   {
      if((tick.flags & (TICK_FLAG_BID | TICK_FLAG_ASK)) != 0) {
         double price = (tick.bid > 0 && tick.ask > 0) ? (tick.bid + tick.ask) / 2.0 : tick.bid;
         update_realtime(price);
      }
      if((tick.flags & TICK_FLAG_LAST) != 0) {
         if(tick.last > 0) update_realtime(tick.last);
      }
   }

   void update_realtime(double price)
   {
      if (!m_initialized) return; 
      
      // Temporary array for realtime calculation: [Bar 0 (tick), Bar 1, Bar 2 ... Bar N-1]
      double temp[];
      ArrayResize(temp, m_period);
      temp[0] = price;
      for (int i = 1; i < m_period; i++)
         temp[i] = m_window[(m_idx - i + m_period) % m_period];
      
      m_value = calculate_rci(temp);
      m_prev_value = m_confirmed_rci; // Previous state was the last confirmed Bar 1
      m_has_inputs = true;
   }

   // Signal Helpers
   int get_color_index() const { return (m_value >= m_prev_value) ? 0 : 1; }

   bool is_crossover_up() const { return (m_prev_value <= -80 && m_value > -80); }
   bool is_crossover_down() const { return (m_prev_value >= 80 && m_value < 80); }

   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_value; }
   virtual double    prev_value() const { return m_prev_value; }
   virtual string    name() const override { return "RCI_Realtime"; }
};
