#ifndef __C_PRICE_ZIG_ZAG_MQH__
#define __C_PRICE_ZIG_ZAG_MQH__

#include "../../core.mqh"
#include "../Indicator.mqh"
#include "CSimpleDraw.mqh"

/**
 * CPriceZigZag
 * ZigZag detection based on Price Action (High/Low).
 * Uses a simpler reversal logic: when new high/low candidate is significantly updated 
 * or a fixed reversal threshold (ATR relative) is met.
 */
class CPriceZigZag : public CIndicator
{
private:
   CSimpleDraw*      m_draw;
   double            m_reversal_threshold; // Gap needed to confirm reversal
   
   double            m_last_val;
   int               m_last_dir;
   int               m_last_peak_dir;     // Direction of last confirmed peak (+1=low confirmed, -1=high confirmed)
   
   bool              m_initialized;
   bool              m_new_peak_occurred;

public:
   CPriceZigZag(double reversal_threshold)
   {
      m_draw = new CSimpleDraw();
      m_reversal_threshold = reversal_threshold;
      reset();
   }

   ~CPriceZigZag()
   {
      if(CheckPointer(m_draw) == POINTER_DYNAMIC) delete m_draw;
   }

   void set_threshold(double t) { m_reversal_threshold = t; }
   
   void initialize_peak(const Bar &bar, int initial_dir)
   {
      double mid = (bar.high + bar.low) / 2.0;
      datetime bar_time = (datetime)(bar.ts_init / 1000000000LL);
      m_last_val = mid;
      m_last_dir = initial_dir;
      m_initialized = true;
      if (initial_dir == 1) // Looking for High
         m_draw.Update(bar.high, 1, bar_time);
      else // Looking for Low
         m_draw.Update(bar.low, -1, bar_time);
   }

   virtual void reset() override
   {
      m_draw.Reset();
      m_last_val = 0;
      m_last_dir = 1; // Start assuming up
      m_last_peak_dir = 0;
      m_initialized = false;
      m_new_peak_occurred = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      double mid = (bar.high + bar.low) / 2.0;
      m_new_peak_occurred = false;
      datetime bar_time = (datetime)(bar.ts_init / 1000000000LL);

      if (!m_initialized) {
         m_last_val = mid;
         m_initialized = true;
         return;
      }

      // Simple reversal logic based on Threshold (Using mid for logic, bar.high/low for drawing)
      if (m_last_dir == 1) { // Current looking for High
         if (mid > m_last_val) {
            m_last_val = mid;
            m_draw.Update(bar.high, 1, bar_time); // Update highest high
         } else if (m_last_val - mid >= m_reversal_threshold) {
            m_last_dir = -1;
            m_last_val = mid;
            m_last_peak_dir = -1; // High confirmed
            m_new_peak_occurred = true;
            m_draw.Update(bar.low, -1, bar_time); // Switch to looking for low
         }
      } else { // Looking for Low
         if (mid < m_last_val) {
            m_last_val = mid;
            m_draw.Update(bar.low, -1, bar_time); // Update lowest low
         } else if (mid - m_last_val >= m_reversal_threshold) {
            m_last_dir = 1;
            m_last_val = mid;
            m_last_peak_dir = 1; // Low confirmed
            m_new_peak_occurred = true;
            m_draw.Update(bar.high, 1, bar_time); // Switch to looking for high
         }
      }
   }

   bool     new_peak_occurred() const { return m_new_peak_occurred; }
   double   last_peak_value()   const { return m_draw.CurrentPeakValue(); }
   datetime last_peak_time()    const { return m_draw.CurrentPeakTime(); }
   int      last_peak_dir()     const { return m_last_peak_dir; }
   
   virtual bool   initialized() const override { return m_initialized; }
   virtual double value()       const override { return m_last_val; }
   virtual string name()        const override { return "PriceZigZag"; }
};

#endif
