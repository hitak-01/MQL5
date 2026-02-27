#ifndef __C_RCI_IMPACT_MQH__
#define __C_RCI_IMPACT_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>

/**
 * CRCIImpact
 * 短期の反転点から次の反転点までの間、長期のRCIがどれだけ変化したか（Impact）を計算する。
 */
class CRCIImpact : public CIndicator
{
private:
   CRCILimitZigZag* m_long;
   CRCILimitZigZag* m_short;
   
   double           m_long_val_at_prev_short_rev;
   double           m_impact;
   double           m_filter_lvl; // フィルタ水準 (60など)
   bool             m_hit;
   bool             m_init;
   
   int              m_last_valid_dir; // 交互性維持用 (1: Valley, -1: Peak)
   
   // 最新の有効な反転情報を保持
   ReversalEvent    m_valid_short_rev;

public:
   CRCIImpact(int lp, int sp, double short_zig_t, double long_zig_t, double u, double lo, double f_lvl = 60.0) 
      : m_impact(0.0), m_hit(false), m_init(false), m_long_val_at_prev_short_rev(EMPTY_VALUE), m_filter_lvl(f_lvl), m_last_valid_dir(0)
   {
      m_long = new CRCILimitZigZag(lp, long_zig_t, u, lo);
      m_short = new CRCILimitZigZag(sp, short_zig_t, u, lo);
      m_valid_short_rev.occurred = false;
   }
   
   ~CRCIImpact()
   {
      if(CheckPointer(m_long) == POINTER_DYNAMIC) delete m_long;
      if(CheckPointer(m_short) == POINTER_DYNAMIC) delete m_short;
   }

   virtual void reset() override
   {
      m_long.reset();
      m_short.reset();
      m_impact = 0.0;
      m_long_val_at_prev_short_rev = EMPTY_VALUE;
      m_hit = false;
      m_init = false;
      m_valid_short_rev.occurred = false;
      m_last_valid_dir = 0;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_hit = false;
      m_valid_short_rev.occurred = false;
      m_long.handle_bar(bar);
      m_short.handle_bar(bar);
      
      if(!m_long.initialized() || !m_short.initialized()) return;
      m_init = true;

      // 短期の反転をチェック
      ReversalEvent rev = m_short.reversal_event();
      if (rev.occurred)
      {
         bool is_valid = false;
         // 対称性と交互性の考慮: 
         // 1. レベルチェック (60/-60)
         // 2. 交互性チェック (前回が山なら次は谷のみ、逆も然り)
         if (rev.new_direction < 0 && rev.value >= m_filter_lvl) {
            if (m_last_valid_dir != -1) is_valid = true; // 山 (Top)
         }
         if (rev.new_direction > 0 && rev.value <= -m_filter_lvl) {
            if (m_last_valid_dir != 1) is_valid = true; // 谷 (Bottom)
         }

         if (is_valid)
         {
            m_last_valid_dir = rev.new_direction;
            m_valid_short_rev = rev;
            double current_long_val = m_long.value();
            
            if (m_long_val_at_prev_short_rev != EMPTY_VALUE)
            {
               m_impact = current_long_val - m_long_val_at_prev_short_rev;
               m_hit = true;
            }
            m_long_val_at_prev_short_rev = current_long_val;
         }
      }
   }

   double impact()   const { return m_impact; }
   bool   hit()      const { return m_hit; }
   double v_long()   const { return m_long.value(); }
   double v_short()  const { return m_short.value(); }
   
   ReversalEvent long_rev()  const { return m_long.reversal_event(); }
   // 全ての反転イベント (フィルタなし) を返す
   ReversalEvent short_rev_all() const { return m_short.reversal_event(); }
   // フィルタリング・交互性チェック済みの短期反転イベントを返す
   ReversalEvent short_rev_valid() const { return m_valid_short_rev; }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return m_hit ? m_impact : EMPTY_VALUE; }
   virtual string name()        const override { return "Impact"; }
};

#endif
