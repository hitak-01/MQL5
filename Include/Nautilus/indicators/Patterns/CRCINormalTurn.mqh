#ifndef __C_RCI_NORMAL_TURN_MQH__
#define __C_RCI_NORMAL_TURN_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>
#include <Nautilus/Collection/Deque.mqh>
#include "CRCIZigEvent.mqh"

/**
 * CRCINormalTurn
 * 内部で短期・長期のRCIZigZagを管理し、両者の反転幅とタイミングからパターンを検知する。
 */
class CRCINormalTurn : public CIndicator
{
private:
   CRCILimitZigZag* m_long;
   CRCILimitZigZag* m_short;
   
   CDequeObj*       m_long_history;
   CDequeObj*       m_short_history;
   
   double           m_long_zig_min_range; // 長期ZigZagの最低移動幅
   double           m_long_cur_level;     // 今回の長期Zig点（山・谷）が到達すべきレベル
   double           m_long_last_level;    // 前回の長期Zig点（山・谷）が到達していたべきレベル
   
   double           m_last_val;
   int              m_hit_dir; 
   bool             m_hit;
   bool             m_init;

public:
   // 短期の設定（レベルチェック）を削除し、長期の最新点と前回点のレベル設定を追加
   CRCINormalTurn(int lp, int sp, double short_zig_t, double long_zig_t, double long_zig_r, double long_cur_l, double long_last_l, double u, double lo) 
      : m_hit(false), m_init(false), m_last_val(EMPTY_VALUE), m_hit_dir(0), 
        m_long_zig_min_range(long_zig_r), m_long_cur_level(long_cur_l), m_long_last_level(long_last_l)
   {
      m_long = new CRCILimitZigZag(lp, long_zig_t, u, lo);
      m_short = new CRCILimitZigZag(sp, short_zig_t, u, lo);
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

      // 1. 短期の反転（確定点）を履歴に保存
      if (m_short.new_peak_occurred())
      {
         m_short_history.Push(new CRCIZigEvent(m_short.reversal_event().time, m_short.last_peak_value(), m_short.reversal_event().new_direction));
      }

      // 2. 長期の反転（確定点）確定時に判定
      if (m_long.new_peak_occurred()) 
      {
         double long_zig_val = m_long.last_peak_value();
         int    long_zig_dir = m_long.reversal_event().new_direction;

         CRCIZigEvent* last_lh = (CRCIZigEvent*)m_long_history.First();
         datetime start_ts = (last_lh != NULL) ? last_lh.ts : 0;

         double dist = (last_lh != NULL) ? MathAbs(long_zig_val - last_lh.val) : 0;

         // A. 底での判定
         // 条件：上昇反転(1) 且つ 今回の谷が指定レベル以下 且つ 前回の山が指定レベル以上 且つ 移動幅が十分
         if (long_zig_dir == 1 && long_zig_val <= -m_long_cur_level && 
             last_lh != NULL && last_lh.val >= m_long_last_level && dist >= m_long_zig_min_range) 
         {
            int count = 0;
            int last_s_dir = 0;
            for(int i = 0; i < m_short_history.Total(); i++)
            {
               CRCIZigEvent* sev = (CRCIZigEvent*)m_short_history.At(i);
               if(sev.ts > start_ts) { 
                  count++; 
                  if(count == 1) last_s_dir = sev.dir; 
               }
               else break;
            }
            // 短期のレベルチェックは行わず、回数と方向のみチェック
            if(count == 1 && last_s_dir == 1) 
            {
               m_hit = true;
               m_last_val = long_zig_val;
               m_hit_dir = 1;
            }
         }
         // B. 天井での判定
         // 条件：下降反転(-1) 且つ 今回の山が指定レベル以上 且つ 前回の谷が指定レベル以下 且つ 移動幅が十分
         else if (long_zig_dir == -1 && long_zig_val >= m_long_cur_level && 
                  last_lh != NULL && last_lh.val <= -m_long_last_level && dist >= m_long_zig_min_range)
         {
            int count = 0;
            int last_s_dir = 0;
            for(int i = 0; i < m_short_history.Total(); i++)
            {
               CRCIZigEvent* sev = (CRCIZigEvent*)m_short_history.At(i);
               if(sev.ts > start_ts) { 
                  count++; 
                  if(count == 1) last_s_dir = sev.dir; 
               }
               else break;
            }
            if(count == 1 && last_s_dir == -1)
            {
               m_hit = true;
               m_last_val = long_zig_val;
               m_hit_dir = -1;
            }
         }
         
         m_long_history.Push(new CRCIZigEvent(m_long.reversal_event().time, long_zig_val, long_zig_dir));
      }
   }

   double v_long()  const { return m_long.value(); }
   double v_short() const { return m_short.value(); }
   int    last_dir() const { return m_hit_dir; }
   
   // 可視化用の反転イベント取得アクセサ
   ReversalEvent long_rev()  const { return m_long.reversal_event(); }
   ReversalEvent short_rev() const { return m_short.reversal_event(); }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return m_hit ? m_last_val : EMPTY_VALUE; }
   virtual string name()        const override { return "NormalTurn"; }
};

#endif
