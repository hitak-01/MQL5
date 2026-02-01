#ifndef __C_RCI_ZIG_ZAG_MQH__
#define __C_RCI_ZIG_ZAG_MQH__

#include "../core.mqh"
#include "Indicator.mqh"
#include "CRCIBarOnly.mqh"
#include "ZigZag/CRCIDir.mqh"
#include "ZigZag/CSimpleDraw.mqh"

/**
 * CRCIZigZag
 * Composite indicator that strictly follows Source/Direction/Draw architecture.
 */
class CRCIZigZag : public CIndicator
{
private:
   CSorceData*       m_src;
   CZZDirection*     m_dir;
   CZZDraw*          m_draw;
   
   bool              m_initialized;
   bool              m_has_inputs;

public:
   CRCIZigZag(int rci_period)
   {
      m_src = new CRCIBarOnly(rci_period);
      m_dir = new CRCIDir();
      m_draw = new CSimpleDraw();
      reset();
   }

   ~CRCIZigZag()
   {
      if(CheckPointer(m_src) == POINTER_DYNAMIC) delete m_src;
      if(CheckPointer(m_dir) == POINTER_DYNAMIC) delete m_dir;
      if(CheckPointer(m_draw) == POINTER_DYNAMIC) delete m_draw;
   }

   virtual void reset() override
   {
      m_src.reset();
      m_dir.CheckHandle();
      m_initialized = false;
      m_has_inputs = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;
      // Note: In this architecture, the calculation is orchestrated in the Actor
      // because it needs multiple buffers. This class serves as a container for components.
      ((CRCIBarOnly*)m_src).handle_bar(bar);
      m_initialized = m_src.initialized();
   }

   virtual void handle_tick(const MqlTick &tick) override {}

   // Component Accessors
   CSorceData*   Source()    { return m_src; }
   CZZDirection* Direction() { return m_dir; }
   CZZDraw*      Draw()      { return m_draw; }

   virtual bool has_inputs() const override { return m_has_inputs; }
   virtual bool initialized() const override { return m_initialized; }
   virtual double value() const override { return m_src.value(); }
   virtual string name() const override { return "RCI_ZigZag_Logic"; }
};

#endif
