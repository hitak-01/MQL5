#ifndef __C_RCI_KINGYO_MQH__
#define __C_RCI_KINGYO_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>
#include <Nautilus/Collection/Deque.mqh>
#include "CRCIZigEvent.mqh"

/**
 * CRCIKingyo
 * 内部で短期RCIと高感度(10.0)RCIZigを管理し、一直線な移動(金魚)を判定する。
 */
class CRCIKingyo : public CIndicator
{
private:
   CRCILimitZigZag* m_long; // 描画・比較用
   CRCILimitZigZag* m_short;
   CRCILimitZigZag* m_sens_short; 
   
   double           m_up, m_lo;
   int              m_min_bars;
   
   int              m_move_dir;
   bool             m_is_straight;
   int              m_dur;
   bool             m_is_k_eligible;
   
   double           m_val_k, m_val_s;
   bool             m_hit_k, m_hit_s;
   int              m_hit_s_dir; // しっぽの方向
   bool             m_init;

public:
   CRCIKingyo(int lp, int sp, double t, double u, double lo, int min_b = 6) 
      : m_up(u), m_lo(lo), m_min_bars(min_b), 
        m_hit_k(false), m_hit_s(false), m_hit_s_dir(0), m_init(false), m_dur(0), m_is_k_eligible(false), m_move_dir(0)
   {
      m_long = new CRCILimitZigZag(lp, t, u, lo);
      m_short = new CRCILimitZigZag(sp, t, u, lo);
      m_sens_short = new CRCILimitZigZag(sp, 10.0, u, lo); // 高感度
   }
   
   ~CRCIKingyo()
   {
      if(CheckPointer(m_long) == POINTER_DYNAMIC) delete m_long;
      if(CheckPointer(m_short) == POINTER_DYNAMIC) delete m_short;
      if(CheckPointer(m_sens_short) == POINTER_DYNAMIC) delete m_sens_short;
   }

   virtual void reset() override
   {
      m_long.reset();
      m_short.reset();
      m_sens_short.reset();
      m_hit_k = m_hit_s = false;
      m_hit_s_dir = 0;
      m_dur = 0;
      m_is_k_eligible = false;
      m_move_dir = 0;
      m_is_straight = true;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_hit_k = m_hit_s = false;
      m_long.handle_bar(bar);
      m_short.handle_bar(bar);
      m_sens_short.handle_bar(bar);
      
      if(!m_long.initialized() || !m_short.initialized() || !m_sens_short.initialized()) return;
      m_init = true;

      double sv = m_short.value();

      if(sv <= m_lo) { m_move_dir = 1;  m_is_straight = true; m_is_k_eligible = false; m_dur = 0; }
      else if(sv >= m_up) { m_move_dir = -1; m_is_straight = true; m_is_k_eligible = false; m_dur = 0; }

      if(m_move_dir != 0 && !m_is_k_eligible)
      {
         if(m_sens_short.new_peak_occurred()) m_is_straight = false;
         if((m_move_dir == 1 && sv >= m_up) || (m_move_dir == -1 && sv <= m_lo))
         {
            if(m_is_straight) m_is_k_eligible = true;
            else m_move_dir = 0; 
         }
      }

      if(m_is_k_eligible)
      {
         m_dur++;
         if(m_dur >= m_min_bars) { m_hit_k = true; m_val_k = sv; }
         if((m_move_dir == 1 && sv < m_up - 2.0) || (m_move_dir == -1 && sv > m_lo + 2.0))
         {
            m_is_k_eligible = false; m_move_dir = 0; m_dur = 0;
         }
      }

      ReversalEvent sr = m_short.reversal_event();
      if(sr.occurred)
      {
         if(m_is_k_eligible && m_dur >= m_min_bars) 
         { 
            m_hit_s = true; 
            m_val_s = sr.value; 
            m_hit_s_dir = sr.new_direction; // 方向を保存
         }
         m_is_k_eligible = false; m_move_dir = 0; m_dur = 0;
      }
   }

   double v_long()  const { return m_long.value(); }
   double v_short() const { return m_short.value(); }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return m_hit_k ? m_val_k : EMPTY_VALUE; }
   virtual string name()        const override { return "Kingyo"; }
   bool   has_shippo()   const { return m_hit_s; }
   double shippo_value() const { return m_val_s; }
   int    shippo_dir()   const { return m_hit_s_dir; } // 追加
};

#endif
