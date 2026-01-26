//+------------------------------------------------------------------+
//|                                                    Indicator.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"
/**
 * Base class for all indicators.
 * Mirrored from Nautilus Trader indicator.pyx.
 */
class CIndicator : public CObject
{
public:
   CIndicator() {}
   virtual ~CIndicator() {}

   /**
    * Handlers.
    */
   virtual void      handle_bar(const Bar &bar) {}
   virtual void      handle_quote_tick(const MqlTick &tick) {}
   virtual void      handle_trade_tick(const MqlTick &tick) {}

   /**
    * Common Properties.
    */
   virtual void      reset() = 0;
   virtual bool      has_inputs() const = 0;
   virtual bool      initialized() const = 0;
   virtual string    name() const = 0;
   virtual double    value() const = 0;
};
//+------------------------------------------------------------------+
