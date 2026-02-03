//+------------------------------------------------------------------+
//|                                                    Indicator.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"
#include <Arrays/ArrayObj.mqh>
#include "../Visualization/IVisualizer.mqh"

/**
 * Base class for all indicators.
 * Implements the "Template Method" pattern for update flow control
 * and the "Observer" pattern for visualization.
 */
class CIndicator : public CObject
{
protected:
   CArrayObj         m_visualizers; // List of IVisualizer*

public:
   CIndicator() {}
   virtual ~CIndicator() {}

   // --- Template Methods (Infrastructure: Do Not Override) ---

   /**
    * Handles a new bar event.
    * 1. Calls user logic (on_bar).
    * 2. Notifies visualizers.
    */
   void handle_bar(const Bar &bar)
   {
      on_bar(bar);
      NotifyVisualizers();
   }
   
   void handle_quote_tick(const MqlTick &tick)
   {
      on_quote_tick(tick);
      NotifyVisualizers();
   }

   void handle_trade_tick(const MqlTick &tick)
   {
      on_trade_tick(tick);
      NotifyVisualizers();
   }

   // --- Visualization Registration (Type-Safe) ---

   /**
    * Registers a visualizer for this indicator.
    * T: The concrete Indicator type (e.g. CRSI).
    * V: The concrete Visualizer type (must implement IVisualizerT<T>).
    */
   template<typename T, typename V>
   void RegisterVisualizer(V* visualizer, const T* self_ptr)
   {
      // 1. Bind the typed pointer (const correctness enforced)
      visualizer.Bind(self_ptr);
      
      // 2. Add to observer list
      m_visualizers.Add(visualizer);
   }

protected:
   // --- Virtual Logic Methods (User: Override These) ---
   
   virtual void on_bar(const Bar &bar) {}
   virtual void on_quote_tick(const MqlTick &tick) {}
   virtual void on_trade_tick(const MqlTick &tick) {}

   // --- Notification Helper ---

   void NotifyVisualizers()
   {
      int total = m_visualizers.Total();
      for(int i=0; i<total; i++)
      {
         IVisualizer* vis = (IVisualizer*)m_visualizers.At(i);
         if(CheckPointer(vis) != POINTER_INVALID)
         {
            vis.OnUpdate();
         }
      }
   }

public:
   // --- Common Properties (Must be const for Visualizer access) ---
   
   virtual void      reset() = 0;
   virtual bool      has_inputs() const = 0;
   virtual bool      initialized() const = 0;
   virtual string    name() const = 0;
   virtual double    value() const = 0;
};
//+------------------------------------------------------------------+
