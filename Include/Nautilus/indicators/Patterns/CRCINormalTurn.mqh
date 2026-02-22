#ifndef __C_RCI_NORMAL_TURN_MQH__
#define __C_RCI_NORMAL_TURN_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>
#include <Nautilus/Collection/Deque.mqh>
#include "CRCIZigEvent.mqh"

/**
 * CRCINormalTurn
 * 内部で短期・長期のRCIZigZagを管理し、両者が過熱圏で反転したことを検知する。
 */
class CRCINormalTurn : public CIndicator
{
private:
   CRCILimitZigZag* m_long;
   CRCILimitZigZag* m_short;
   
   CDequeObj*       m_long_history;
   CDequeObj*       m_short_history;
   
   double           m_last_val;
   int              m_hit_dir; 
   bool             m_hit;
   bool             m_init;

public:
   // 短期・長期それぞれの反転感度(Threshold)で初期化
   CRCINormalTurn(int lp, int sp, double short_zig_threshold, double long_zig_threshold, double u, double lo) 
      : m_hit(false), m_init(false), m_last_val(EMPTY_VALUE), m_hit_dir(0)
   {
      m_long = new CRCILimitZigZag(lp, long_zig_threshold, u, lo);
      m_short = new CRCILimitZigZag(sp, short_zig_threshold, u, lo);
      m_long_history = new CDequeObj(10);
      m_short_history = new CDequeObj(20);
   }
   
   ~CRCINormalTurn()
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
      m_hit_dir = 0;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_hit = false;
      m_long.handle_bar(bar);
      m_short.handle_bar(bar);
      
      if(!m_long.initialized() || !m_short.initialized()) return;
      m_init = true;

      // 1. 短期のZigZag反転（確定山・谷）を履歴に保存
      if (m_short.new_peak_occurred())
      {
         m_short_history.Push(new CRCIZigEvent(m_short.last_peak_time(), m_short.last_peak_value(), m_short.reversal_event().new_direction));
      }

      // 2. 長期のZigZag反転（確定山・谷）が発生した瞬間に判定
      if (m_long.new_peak_occurred()) 
      {
         double long_zig_val = m_long.last_peak_value();
         int    long_zig_dir = m_long.reversal_event().new_direction;

         CRCIZigEvent* last_lh = (CRCIZigEvent*)m_long_history.First();
         datetime start_ts = (last_lh != NULL) ? last_lh.ts : 0;

         // A. 底での判定：長期が -80 以下の谷を確定させた
         if (long_zig_dir == 1 && long_zig_val <= -80.0) 
         {
            int count = 0;
            int last_s_dir = 0;
            double last_s_val = 0;
            
            for(int i = 0; i < m_short_history.Total(); i++)
            {
               CRCIZigEvent* sev = (CRCIZigEvent*)m_short_history.At(i);
               if(sev.ts > start_ts) { 
                  count++; 
                  last_s_dir = sev.dir; 
                  last_s_val = sev.val; 
               }
               else break;
            }

            // 短期の直近反転も「上向き(1)」かつ「-80以下」の谷であること
            if(count == 1 && last_s_dir == 1 && last_s_val <= -80.0) 
            {
               m_hit = true;
               m_last_val = long_zig_val;
               m_hit_dir = 1;
            }
         }
         // B. 天井での判定：長期が 80 以上の山を確定させた
         else if (long_zig_dir == -1 && long_zig_val >= 80.0)
         {
            int count = 0;
            int last_s_dir = 0;
            double last_s_val = 0;
            
            for(int i = 0; i < m_short_history.Total(); i++)
            {
               CRCIZigEvent* sev = (CRCIZigEvent*)m_short_history.At(i);
               if(sev.ts > start_ts) { 
                  count++; 
                  last_s_dir = sev.dir; 
                  last_s_val = sev.val; 
               }
               else break;
            }

            // 短期の直近反転も「下向き(-1)」かつ「80以上」の山であること
            if(count == 1 && last_s_dir == -1 && last_s_val >= 80.0)
            {
               m_hit = true;
               m_last_val = long_zig_val;
               m_hit_dir = -1;
            }
         }
         
         // 今回の長期確定ポイントを履歴に保存
         m_long_history.Push(new CRCIZigEvent(m_long.last_peak_time(), long_zig_val, long_zig_dir));
      }
   }

   double v_long()  const { return m_long.value(); }
   double v_short() const { return m_short.value(); }
   int    last_dir() const { return m_hit_dir; }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return m_hit ? m_last_val : EMPTY_VALUE; }
   virtual string name()        const override { return "NormalTurn"; }
};

#endif
