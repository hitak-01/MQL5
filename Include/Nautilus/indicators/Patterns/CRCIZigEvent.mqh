#ifndef __C_RCI_ZIG_EVENT_MQH__
#define __C_RCI_ZIG_EVENT_MQH__
#include <Object.mqh>

class CRCIZigEvent : public CObject {
public:
   datetime ts;
   double   val;
   int      dir;  // 1: UPへ, -1: DOWNへ
   
   CRCIZigEvent(datetime t, double v, int d) : ts(t), val(v), dir(d) {}
};
#endif
