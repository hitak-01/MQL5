#ifndef __C_RCI_IMPACT_MQH__
#define __C_RCI_IMPACT_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>

/**
 * CRCIImpact
 * 短期の反転点における、長期RCIの「前回反転時からの差分」を計算する。
 */
class CRCIImpact : public CIndicator
{
private:
   CRCILimitZigZag* m_long;
   CRCILimitZigZag* m_short;
   
   double           m_long_val_at_prev_short_rev;
   double           m_impact;
   double           m_filter_lvl; 
   bool             m_hit;
   bool             m_init;
   
   ReversalEvent    m_last_rev;
   bool             m_curr_rev_is_valid;
   bool             m_prev_rev_is_valid;

public:
   CRCIImpact(int lp, int sp, double short_zig_t, double long_zig_t, double u, double lo, double f_lvl = 60.0) 
      : m_impact(0.0), m_hit(false), m_init(false), m_long_val_at_prev_short_rev(EMPTY_VALUE), m_filter_lvl(f_lvl)
   {
      m_long = new CRCILimitZigZag(lp, long_zig_t, u, lo);
      m_short = new CRCILimitZigZag(sp, short_zig_t, u, lo);
      m_last_rev.occurred = false;
      m_curr_rev_is_valid = false;
      m_prev_rev_is_valid = false;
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
      m_last_rev.occurred = false;
      m_curr_rev_is_valid = false;
      m_prev_rev_is_valid = false;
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

      ReversalEvent rev = m_short.reversal_event();
      if (rev.occurred)
      {
         m_last_rev = rev;
         
         // 今回の有効判定 (60 or -60)
         bool is_valid = false;
         if (rev.new_direction < 0 && rev.value >= m_filter_lvl)  is_valid = true; // Peak
         if (rev.new_direction > 0 && rev.value <= -m_filter_lvl) is_valid = true; // Valley
         
         // 履歴の更新
         m_prev_rev_is_valid = m_curr_rev_is_valid;
         m_curr_rev_is_valid = is_valid;

         // インパクトの計算：2点の差 (今回の長期RCI - 前回の短期反転時の長期RCI)
         if (m_long_val_at_prev_short_rev != EMPTY_VALUE)
         {
            m_impact = current_long_val - m_long_val_at_prev_short_rev;
            m_hit = true;
         }
         
         // 次の計算のために保存
         m_long_val_at_prev_short_rev = current_long_val;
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
