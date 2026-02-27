#ifndef __C_RCI_IMPACT_MQH__
#define __C_RCI_IMPACT_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>

/**
 * CRCIImpact
 * 短期の反転区間内における、長期RCIの振幅（高値と安値の差）を計算する。
 */
class CRCIImpact : public CIndicator
{
private:
   CRCILimitZigZag* m_long;
   CRCILimitZigZag* m_short;
   
   double           m_impact;
   double           m_filter_lvl; 
   bool             m_hit;
   bool             m_init;
   
   // 区間内の長期RCIの高低を追跡
   double           m_range_max;
   double           m_range_min;
   
   ReversalEvent    m_last_rev;
   bool             m_curr_rev_is_valid;
   bool             m_prev_rev_is_valid;

public:
   CRCIImpact(int lp, int sp, double short_zig_t, double long_zig_t, double u, double lo, double f_lvl = 60.0) 
      : m_impact(0.0), m_hit(false), m_init(false), m_filter_lvl(f_lvl)
   {
      m_long = new CRCILimitZigZag(lp, long_zig_t, u, lo);
      m_short = new CRCILimitZigZag(sp, short_zig_t, u, lo);
      m_last_rev.occurred = false;
      m_curr_rev_is_valid = false;
      m_prev_rev_is_valid = false;
      m_range_max = -DBL_MAX;
      m_range_min = DBL_MAX;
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
      m_hit = false;
      m_init = false;
      m_last_rev.occurred = false;
      m_curr_rev_is_valid = false;
      m_prev_rev_is_valid = false;
      m_range_max = -DBL_MAX;
      m_range_min = DBL_MAX;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_hit = false;
      m_last_rev.occurred = false;
      
      m_long.handle_bar(bar);
      m_short.handle_bar(bar);
      
      if(!m_long.initialized() || !m_short.initialized()) return;
      m_init = true;

      double current_long_val = m_long.value();

      // 短期の反転をチェック
      ReversalEvent rev = m_short.reversal_event();
      if (rev.occurred)
      {
         m_last_rev = rev;
         
         // 今回の有効判定 (60 or -60)
         bool is_valid = false;
         if (rev.new_direction < 0 && rev.value >= m_filter_lvl)  is_valid = true; // Peak (山)
         if (rev.new_direction > 0 && rev.value <= -m_filter_lvl) is_valid = true; // Valley (谷)
         
         // インパクトの計算：区間内の「高値 - 安値」
         if (m_range_max != -DBL_MAX && m_range_min != DBL_MAX)
         {
            m_impact = m_range_max - m_range_min;
            m_hit = true;
         }

         // 履歴の更新
         m_prev_rev_is_valid = m_curr_rev_is_valid;
         m_curr_rev_is_valid = is_valid;

         // 次の区間のためにトラッカーを初期化（今回の反転時の値からスタート）
         m_range_max = current_long_val;
         m_range_min = current_long_val;
      }
      else
      {
         // 反転していない間、長期RCIの最高値と最安値を更新し続ける
         if (current_long_val > m_range_max) m_range_max = current_long_val;
         if (current_long_val < m_range_min) m_range_min = current_long_val;
      }
   }

   double impact()   const { return m_impact; }
   bool   hit()      const { return m_hit; }
   double v_long()   const { return m_long.value(); }
   double v_short()  const { return m_short.value(); }
   
   ReversalEvent long_rev()      const { return m_long.reversal_event(); }
   ReversalEvent last_short_rev() const { return m_last_rev; }
   
   bool is_curr_rev_valid()   const { return m_curr_rev_is_valid; }
   bool is_connection_valid() const { return m_curr_rev_is_valid && m_prev_rev_is_valid; }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return m_hit ? m_impact : EMPTY_VALUE; }
   virtual string name()        const override { return "Impact"; }
};

#endif
