#ifndef __C_RCI_KINGYO_MQH__
#define __C_RCI_KINGYO_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>
#include <Nautilus/Collection/Deque.mqh>
#include "CRCIZigEvent.mqh"

/**
 * CRCIKingyo
 * 内部で短期RCIの一直線な移動（金魚）と、それに対応する長期の大きな波の反転を判定する。
 */
class CRCIKingyo : public CIndicator
{
private:
   CRCILimitZigZag* m_long;
   CRCILimitZigZag* m_short;
   CRCILimitZigZag* m_sens_short; // 高感度（一直線な移動を判定するため）
   
   CDequeObj*       m_long_history;
   
   double           m_long_zig_min_range; // 長期ZigZagの最低移動幅
   double           m_long_cur_level;     // 今回の長期Zig点（山・谷）が到達すべきレベル
   double           m_long_last_level;    // 前回の長期Zig点を評価するレベル
   
   int              m_min_bars;
   
   int              m_move_dir;
   bool             m_is_straight;
   int              m_dur;
   bool             m_is_k_eligible;
   
   double           m_val_k, m_val_s;
   bool             m_hit_k, m_hit_s;
   int              m_hit_s_dir;
   bool             m_init;

public:
   CRCIKingyo(int lp, int sp, double short_zig_t, double long_zig_t, double long_zig_r, double long_cur_l, double long_last_l, double u, double lo, int min_b = 6) 
      : m_hit_k(false), m_hit_s(false), m_hit_s_dir(0), m_init(false), m_dur(0), m_is_k_eligible(false), 
        m_move_dir(0), m_is_straight(true), m_min_bars(min_b),
        m_long_zig_min_range(long_zig_r), m_long_cur_level(long_cur_l), m_long_last_level(long_last_l)
   {
      m_long = new CRCILimitZigZag(lp, long_zig_t, u, lo);
      m_short = new CRCILimitZigZag(sp, short_zig_t, u, lo);
      m_sens_short = new CRCILimitZigZag(sp, 10.0, u, lo); // 超高感度
      m_long_history = new CDequeObj(10);
   }
   
   ~CRCIKingyo()
   {
      if(CheckPointer(m_long) == POINTER_DYNAMIC) delete m_long;
      if(CheckPointer(m_short) == POINTER_DYNAMIC) delete m_short;
      if(CheckPointer(m_sens_short) == POINTER_DYNAMIC) delete m_sens_short;
      if(CheckPointer(m_long_history) == POINTER_DYNAMIC) delete m_long_history;
   }

   virtual void reset() override
   {
      m_long.reset();
      m_short.reset();
      m_sens_short.reset();
      m_long_history.Clear();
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
      double lv_upper = 80.0; // 固定レベル (UPPER)
      double lv_lower = -80.0; // 固定レベル (LOWER)

      // 1. 金魚（直線移動）の判定ロジック
      if(sv <= lv_lower) { 
         if(m_move_dir != 1) PrintFormat("[KINGYO DEBUG] %s started UPWARD monitor (sv: %.2f)", TimeToString(bar.ts_init/1000000000LL), sv);
         m_move_dir = 1;  m_is_straight = true; m_is_k_eligible = false; m_dur = 0; 
      }
      else if(sv >= lv_upper) { 
         if(m_move_dir != -1) PrintFormat("[KINGYO DEBUG] %s started DOWNWARD monitor (sv: %.2f)", TimeToString(bar.ts_init/1000000000LL), sv);
         m_move_dir = -1; m_is_straight = true; m_is_k_eligible = false; m_dur = 0; 
      }

      if(m_move_dir != 0 && !m_is_k_eligible)
      {
         if(m_sens_short.new_peak_occurred()) {
            PrintFormat("[KINGYO DEBUG] %s Straight broken by short peak (val: %.2f)", TimeToString(bar.ts_init/1000000000LL), m_sens_short.last_peak_value());
            m_is_straight = false;
         }
         if((m_move_dir == 1 && sv >= lv_upper) || (m_move_dir == -1 && sv <= lv_lower))
         {
            if(m_is_straight) {
               PrintFormat("[KINGYO DEBUG] %s ELIGIBLE reached target zone (sv: %.2f)", TimeToString(bar.ts_init/1000000000LL), sv);
               m_is_k_eligible = true;
            } else {
               PrintFormat("[KINGYO DEBUG] %s Target reached but NOT straight", TimeToString(bar.ts_init/1000000000LL));
               m_move_dir = 0; 
            }
         }
      }

      // 金魚状態の維持と通知
      if(m_is_k_eligible)
      {
         m_dur++;
         if(m_dur >= m_min_bars) { m_hit_k = true; m_val_k = sv; }
         if((m_move_dir == 1 && sv < lv_upper - 2.0) || (m_move_dir == -1 && sv > lv_lower + 2.0))
         {
            PrintFormat("[KINGYO DEBUG] %s EXIT eligible zone (sv: %.2f)", TimeToString(bar.ts_init/1000000000LL), sv);
            m_is_k_eligible = false; m_move_dir = 0; m_dur = 0;
         }
      }

      // 2. しっぽ（反転）の判定：長期の大きな波の確定に合わせる
      if (m_long.new_peak_occurred()) 
      {
         double long_zig_val = m_long.last_peak_value();
         int    long_zig_dir = m_long.reversal_event().new_direction;

         CRCIZigEvent* last_lh = (CRCIZigEvent*)m_long_history.First();
         double dist = (last_lh != NULL) ? MathAbs(long_zig_val - last_lh.val) : 0;

         PrintFormat("[KINGYO DEBUG] %s Long Peak Occurred (dir: %d, val: %.2f, dist: %.2f, eligible: %d, dur: %d)", 
            TimeToString(bar.ts_init/1000000000LL), long_zig_dir, long_zig_val, dist, m_is_k_eligible, m_dur);

         // 長期が確定し、且つ金魚状態である場合の判定
         if (m_is_k_eligible && m_dur >= m_min_bars)
         {
            // A. 底からの反転：長期が上向き(1)且つ諸条件を満たす
            if (long_zig_dir == 1 && long_zig_val <= -m_long_cur_level && 
                last_lh != NULL && last_lh.val >= m_long_last_level && dist >= m_long_zig_min_range) 
            {
               PrintFormat("[KINGYO DEBUG] %s SHIPPO HIT (UP)", TimeToString(bar.ts_init/1000000000LL));
               m_hit_s = true;
               m_val_s = long_zig_val;
               m_hit_s_dir = 1;
            }
            // B. 天井からの反転：長期が下向き(-1)且つ諸条件を満たす
            else if (long_zig_dir == -1 && long_zig_val >= m_long_cur_level && 
                     last_lh != NULL && last_lh.val <= -m_long_last_level && dist >= m_long_zig_min_range)
            {
               PrintFormat("[KINGYO DEBUG] %s SHIPPO HIT (DOWN)", TimeToString(bar.ts_init/1000000000LL));
               m_hit_s = true;
               m_val_s = long_zig_val;
               m_hit_s_dir = -1;
            }
         }
         
         m_long_history.Push(new CRCIZigEvent(m_long.last_peak_time(), long_zig_val, long_zig_dir));
         
         // 長期が確定したため、現在の金魚状態はリセットする（しっぽが出た後のため）
         m_is_k_eligible = false; m_move_dir = 0; m_dur = 0;
      }
   }

   double v_long()  const { return m_long.value(); }
   double v_short() const { return m_short.value(); }
   int    shippo_dir()   const { return m_hit_s_dir; }
   bool   has_shippo()   const { return m_hit_s; }
   double shippo_value() const { return m_val_s; }

   ReversalEvent long_rev()  const { return m_long.reversal_event(); }
   ReversalEvent short_rev() const { return m_short.reversal_event(); }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return m_hit_k ? m_val_k : EMPTY_VALUE; }
   virtual string name()        const override { return "Kingyo"; }
};

#endif
