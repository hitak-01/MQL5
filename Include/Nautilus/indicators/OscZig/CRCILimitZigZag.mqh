#ifndef __C_RCI_LIMIT_ZIG_ZAG_MQH__
#define __C_RCI_LIMIT_ZIG_ZAG_MQH__

#include "../../core.mqh"
#include "../Indicator.mqh"
#include "CRCIBarOnly.mqh"
#include "CRCIDirLimit.mqh"
#include "CSimpleDraw.mqh"

/**
 * CRCILimitZigZag
 * Wrapper indicator using CRCIDirLimit logic.
 */
class CRCILimitZigZag : public CIndicator
{
private:
   CIndicator*       m_src;
   CRCIDirLimit*     m_dir;
   CSimpleDraw*      m_draw;
   
   bool              m_initialized;
   bool              m_has_inputs;
   
   double            m_last_peak_val;
   datetime          m_last_peak_time;
   bool              m_new_peak_occurred;

public:
   CRCILimitZigZag(int rci_period, double threshold, double upper_level, double lower_level)
   {
      m_src = new CRCIBarOnly(rci_period);
      m_dir = new CRCIDirLimit(threshold, upper_level, lower_level);
      m_draw = new CSimpleDraw();
      reset();
   }

   ~CRCILimitZigZag()
   {
      if(CheckPointer(m_src) == POINTER_DYNAMIC) delete m_src;
      if(CheckPointer(m_dir) == POINTER_DYNAMIC) delete m_dir;
      if(CheckPointer(m_draw) == POINTER_DYNAMIC) delete m_draw;
   }

   virtual void reset() override
   {
      m_src.reset();
      m_dir.Reset();
      m_draw.Reset();
      m_initialized = false;
      m_has_inputs = false;
      m_last_peak_val = EMPTY_VALUE;
      m_last_peak_time = 0;
      m_new_peak_occurred = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;
      m_src.handle_bar(bar);
      m_new_peak_occurred = false;

      if (m_src.initialized()) {
         m_initialized = true;
         double val = m_src.value();
         
         // Use Open Time (ts_init) to represent the bar time
         datetime bar_time = (datetime)(bar.ts_init / 1000000000LL);
         
         // Pass time to Update for reversal tracking
         int dir_val = m_dir.Update(val, bar_time);
         
         if (m_draw.Update(val, dir_val, bar_time)) {
            m_new_peak_occurred = true;
            m_last_peak_val = m_draw.CurrentPeakValue();
            m_last_peak_time = m_draw.CurrentPeakTime();
         }
      }
   }

   virtual void handle_tick(const MqlTick &tick) override {}

   bool     new_peak_occurred() const { return m_new_peak_occurred; }
   double   last_peak_value()   const { return m_last_peak_val; }
   datetime last_peak_time()    const { return m_last_peak_time; }
   
   // Reversal event accessor
   ReversalEvent reversal_event() const { return m_dir.GetReversalEvent(); }

   virtual bool has_inputs() const override { return m_has_inputs; }
   virtual bool initialized() const override { return m_initialized; }
   virtual double value() const override { return m_src.value(); }
   virtual string name() const override { return "RCI_Limit_ZigZag"; }
};

#endif
