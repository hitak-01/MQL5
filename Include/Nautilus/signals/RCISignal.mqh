//+------------------------------------------------------------------+
//|                                                   RCISignal.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_RCI_SIGNAL_MQH
#define NAUTILUS_RCI_SIGNAL_MQH

#include <nautilus/Signal.mqh>
#include <nautilus/indicators/RCIRealtime.mqh>

/**
 * CRCISignal
 * Signal generator based on RCI crossovers.
 */
class CRCISignal : public CSignal
{
private:
   CRCIRealtime *m_rci;

public:
   CRCISignal(int period)
   {
      m_rci = new CRCIRealtime(period);
      add_dependency(m_rci);
   }

   virtual bool isUpSignal(const Bar &bar) override 
   { 
      return m_rci.is_crossover_up(); 
   }

   virtual bool isDownSignal(const Bar &bar) override 
   { 
      return m_rci.is_crossover_down(); 
   }

   virtual string name() const override { return "RCISignal"; }
   virtual bool initialized() const override { return m_rci.initialized(); }
   virtual bool has_inputs() const override { return m_rci.has_inputs(); }
};

#endif
