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
   void      handle_bar(const Bar &bar) override
   {
      // 1. Update all dependency indicators
      for(int i=0; i<m_dependencies.Total(); i++)
      {
         CIndicator *ind = (CIndicator*)m_dependencies.At(i);
         ind.handle_bar(bar);
      }
 on_bar(bar);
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
   }//
   

   virtual void      on_bar(const Bar &bar) {}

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
//| Helper for Combined Signal                                       |
//+------------------------------------------------------------------+
class CSignalCondition : public CObject
{
public:
   CSignal *sig;
   int      expected;   // Target value for 'Up' direction or Filter match
   bool     is_filter;
   
   CSignalCondition(CSignal *s, int e, bool f) 
      : sig(s), expected(e), is_filter(f) {}
};

//+------------------------------------------------------------------+
//| Combined Signal (Aggregator)                                     |
//+------------------------------------------------------------------+
class CCombinedSignal : public CSignal
{
protected:
   CArrayObj m_conditions;

public:
   CCombinedSignal() { m_conditions.FreeMode(true); }
   virtual ~CCombinedSignal() { m_conditions.Clear(); }

   /**
    * Add a filter signal. 
    * The signal MUST match the expected value (0, 1, -1) for both directions.
    */
   void addFilterSignal(CSignal *sig, int expected)
   {
      add_dependency(sig);
      m_conditions.Add(new CSignalCondition(sig, expected, true));
   }

   /**
    * Add a symmetry signal.
    * expected: What value do we expect from this signal when looking for an 'UP' move?
    * 1: Expect 1 for up, -1: Expect -1 for up (Inverted).
    */
   void addSymmetrySignal(CSignal *sig, int expected = 1)
   {
      add_dependency(sig);
      m_conditions.Add(new CSignalCondition(sig, expected, false));
   }

   virtual bool isUpSignal(const Bar &bar) override
   {
      if(m_conditions.Total() == 0) return false;
      bool has_symmetry = false;

      for(int i = 0; i < m_conditions.Total(); i++)
      {
         CSignalCondition *c = (CSignalCondition*)m_conditions.At(i);
         if(c.is_filter)
         {
            if((int)c.sig.value() != c.expected) return false;
         }
         else
         {
            has_symmetry = true;
            // Up search: value must match the defined 'expected'
            if((int)c.sig.value() != c.expected) return false;
         }
      }
      return has_symmetry;
   }

   virtual bool isDownSignal(const Bar &bar) override
   {
      if(m_conditions.Total() == 0) return false;
      bool has_symmetry = false;

      for(int i = 0; i < m_conditions.Total(); i++)
      {
         CSignalCondition *c = (CSignalCondition*)m_conditions.At(i);
         if(c.is_filter)
         {
            // Filters are direction-agnostic
            if((int)c.sig.value() != c.expected) return false;
         }
         else
         {
            has_symmetry = true;
            // Down search: value must match the polar opposite of 'expected'
            if((int)c.sig.value() != -c.expected) return false;
         }
      }
      return has_symmetry;
   }
   virtual bool has_inputs() const override
   {
      if(m_conditions.Total() == 0) return false;
      for(int i = 0; i < m_conditions.Total(); i++)
      {
         CSignalCondition *c = (CSignalCondition*)m_conditions.At(i);
         if(!c.sig.has_inputs()) return false;
      }
      return true;
   }

   virtual bool initialized() const override
   {
      if(m_conditions.Total() == 0) return false;
      for(int i = 0; i < m_conditions.Total(); i++)
      {
         CSignalCondition *c = (CSignalCondition*)m_conditions.At(i);
         if(!c.sig.initialized()) return false;
      }
      return true;
   }
};

//+------------------------------------------------------------------+
#endif
