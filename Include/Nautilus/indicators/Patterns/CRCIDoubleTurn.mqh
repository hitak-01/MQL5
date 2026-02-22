#ifndef __C_RCI_DOUBLE_TURN_MQH__
#define __C_RCI_DOUBLE_TURN_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>
#include <Nautilus/Collection/Deque.mqh>
#include "CRCIZigEvent.mqh"

/**
 * CRCIDoubleTurn
 * 内部で短期・長期のRCIZigZagを管理し、それらの関係から2山(3回以上の反転)を判定する。
 */
class CRCIDoubleTurn : public CIndicator
{
private:
   CRCILimitZigZag* m_long;
   CRCILimitZigZag* m_short;
   CDequeObj*       m_long_history;
   CDequeObj*       m_short_history;
   
   double           m_last_val;
   bool             m_hit;
   bool             m_init;

public:
   CRCIDoubleTurn(int lp, int sp, double t, double u, double lo) 
      : m_hit(false), m_init(false), m_last_val(EMPTY_VALUE)
   {
      m_long = new CRCILimitZigZag(lp, t, u, lo);
      m_short = new CRCILimitZigZag(sp, t, u, lo);
      m_long_history = new CDequeObj(10);
      m_short_history = new CDequeObj(20);
   }
   
   ~CRCIDoubleTurn()
   {
      if(CheckPointer(m_long) == POINTER_DYNAMIC) delete m_long;
      if(CheckPointer(m_short) == POINTER_DYNAMIC) delete m_short;
      if(CheckPointer(m_long_history) == POINTER_DYNAMIC) delete m_long_history;
      if(CheckPointer(m_short_history) == POINTER_DYNAMIC) delete m_short_history;
   }

   virtual void reset() override
   {
      m_long.reset();
      m_short.reset();
      m_long_history.Clear();
      m_short_history.Clear();
      m_hit = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_hit = false;
      m_long.handle_bar(bar);
      m_short.handle_bar(bar);

      if(!m_long.initialized() || !m_short.initialized()) return;
      m_init = true;

      ReversalEvent sr = m_short.reversal_event();
      if(sr.occurred)
      {
         m_short_history.Push(new CRCIZigEvent(sr.time, sr.value, sr.new_direction));
      }

      ReversalEvent lr = m_long.reversal_event();
      if(lr.occurred)
      {
         CRCIZigEvent* prev_lr = (CRCIZigEvent*)m_long_history.First();
         datetime start_ts = (prev_lr != NULL) ? prev_lr.ts : 0;
         
         int count = 0;
         for(int i = 0; i < m_short_history.Total(); i++)
         {
            CRCIZigEvent* sev = (CRCIZigEvent*)m_short_history.At(i);
            if(sev.ts > start_ts) count++;
            else break;
         }

         if(count >= 3)
         {
            m_hit = true;
            m_last_val = lr.value;
         }
         m_long_history.Push(new CRCIZigEvent(lr.time, lr.value, lr.new_direction));
      }
   }

   double v_long()  const { return m_long.value(); }
   double v_short() const { return m_short.value(); }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return m_hit ? m_last_val : EMPTY_VALUE; }
   virtual string name()        const override { return "DoubleTurn"; }
};

#endif
