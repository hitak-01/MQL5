//+------------------------------------------------------------------+
//|                                                  IVisualizer.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include <Object.mqh>

/**
 * IVisualizer interface.
 * Represents an object that can be notified to update its visualization.
 */
class IVisualizer : public CObject
{
public:
   /**
    * Called when the observed object has changed.
    */
   virtual void OnUpdate() = 0;
};

/**
 * Generic Visualizer Interface for Type-Safe Binding.
 * T: The specific Indicator type (e.g. CRSI)
 */
template<typename T>
class IVisualizerT : public IVisualizer
{
public:
   /**
    * Bind a specific indicator instance (Read-Only).
    */
   virtual void Bind(const T* indicator) = 0;
};
//+------------------------------------------------------------------+
