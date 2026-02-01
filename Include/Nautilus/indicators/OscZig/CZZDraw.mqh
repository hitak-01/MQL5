#ifndef __C_ZZ_DRAW_MQH__
#define __C_ZZ_DRAW_MQH__

#include "../../core.mqh"

/**
 * CZZDraw
 * Stateful ZigZag peak/trough identification.
 */
class CZZDraw : public CObject {
public:
   virtual bool Update(double value, int direction, datetime time) = 0;
   
   virtual datetime CurrentExtremeTime() const = 0;
   virtual double   CurrentExtremeValue() const = 0;
   virtual bool     IsCurrentExtremeHigh() const = 0;
   
   virtual datetime LastConfirmedTime() const = 0;
   virtual double   LastConfirmedValue() const = 0;
   virtual bool     IsLastConfirmedHigh() const = 0;
   
   virtual bool     IsNewConfirmed() const = 0;
   virtual bool     IsExtremeMoved() const = 0;
   
   virtual void Reset() = 0;
};

#endif
