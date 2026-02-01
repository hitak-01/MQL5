#ifndef __C_ZZ_DIRECTION_MQH__
#define __C_ZZ_DIRECTION_MQH__

#include "../../core.mqh"

/**
 * CZZDirection
 * Stateful trend identification for ZigZag.
 */
class CZZDirection : public CObject {
public:
   virtual int Update(double value) = 0;
   virtual int Direction() const = 0;
   virtual void Reset() = 0;
};

#endif
