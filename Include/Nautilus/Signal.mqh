//+------------------------------------------------------------------+
//|                                                       Signal.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_SIGNAL_MQH
#define NAUTILUS_SIGNAL_MQH

#include <nautilus/core.mqh>

//+------------------------------------------------------------------+
//| Base Signal Class                                                |
//+------------------------------------------------------------------+
class CSignal : public CIndicator
{
protected:
   int               m_signal;       // 1: Buy, -1: Sell, 0: None
   CArrayObj         m_dependencies; // Child indicators that this signal depends on

public:
                     CSignal() : m_signal(0) 
                     {
                        m_dependencies.FreeMode(true); // Signal owns these indicators and will delete them
                     }
   virtual          ~CSignal() { m_dependencies.Clear(); }

   /**
    * Register a dependency indicator that should be updated before signal calculation.
    */
   void              add_dependency(CIndicator *ind)
   {
      if(ind == NULL) return;
      for(int i=0; i<m_dependencies.Total(); i++) if(m_dependencies.At(i) == ind) return;
      m_dependencies.Add(ind);
   }

   /**
    * Handles tick updates. Updates all dependencies first.
    */
   virtual void      handle_tick(const MqlTick &tick) override
   {
      for(int i=0; i<m_dependencies.Total(); i++)
      {
         CIndicator *ind = (CIndicator*)m_dependencies.At(i);
         ind.handle_tick(tick);
      }
   }

   /**
    * Handles bar close. Updates all dependencies first, then runs signal logic.
    */
   virtual void      handle_bar(const Bar &bar) override
   {
      // 1. Update all dependency indicators
      for(int i=0; i<m_dependencies.Total(); i++)
      {
         CIndicator *ind = (CIndicator*)m_dependencies.At(i);
         ind.handle_bar(bar);
      }

      // 2. Process Signal Logic
      m_signal = 0;
      if(isUpSignal(bar))
      {
         m_signal = 1;
      }
      else if(isDownSignal(bar))
      {
         m_signal = -1;
      }
   }

   // --- Virtual Signal Conditions (Override these) ---
   virtual bool      isUpSignal(const Bar &bar) { return false; }
   virtual bool      isDownSignal(const Bar &bar) { return false; }

   // --- CIndicator Interface Implementation ---
   virtual double    value() const override { return (double)m_signal; }
   virtual void      reset() override 
   { 
      m_signal = 0; 
      for(int i=0; i<m_dependencies.Total(); i++)
      {
         CIndicator *ind = (CIndicator*)m_dependencies.At(i);
         ind.reset();
      }
   }
   
   // Pure virtual methods from CIndicator must still be implemented by concrete signals:
   // - name()
   // - has_inputs()
   // - initialized()
};
//+------------------------------------------------------------------+
#endif
