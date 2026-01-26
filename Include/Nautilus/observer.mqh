//+------------------------------------------------------------------+
//|                                                     observer.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "core.mqh"

/**
 * Interface for components that want to be notified of new bars.
 * Classic Observer pattern for MQL5 compatibility.
 */
interface IBarObserver
{
   void on_bar(const Bar &bar);
};

/**
 * Interface for components that want to be notified of indicator updates.
 */
interface IIndicatorObserver
{
   virtual void      on_indicator_update(const CIndicator* indicator) = 0;
};

/**
 * Interface for signals.
 */
interface ISignalObserver
{
   virtual void      on_signal(const string name, double value) = 0;
};
//+------------------------------------------------------------------+
