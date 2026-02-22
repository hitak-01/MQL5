#ifndef __C_RCI_KINGYO_MQH__
#define __C_RCI_KINGYO_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh> 

class CRCIKingyo : public CIndicator
{
private:
   CRCILimitZigZag* m_long; 
   double           m_up, m_lo;
   
   int              m_curr_zone; 
   int              m_curr_dur;
   
   int              m_last_extreme_zone;
   int              m_last_extreme_dur;
   
   int              m_hit_k_up;
   int              m_hit_k_dn;
   bool             m_hit_dot_up; // 上の過熱圏に到達したときのドット
   bool             m_hit_dot_dn; // 下の過熱圏に到達したときのドット
   
   int              m_line_color_index;
   
   double           m_curr_val;
   bool             m_init;

public:
   CRCIKingyo(int lp, double u, double lo) 
      : m_up(u), m_lo(lo), m_curr_zone(0), m_curr_dur(0), 
        m_last_extreme_zone(0), m_last_extreme_dur(0),
        m_hit_k_up(0), m_hit_k_dn(0), m_hit_dot_up(false), m_hit_dot_dn(false), 
        m_line_color_index(0), m_init(false)
   {
      // 内部で長期RCIの生値を取得するためだけに利用
      m_long = new CRCILimitZigZag(lp, 15.0, u, lo); 
   }
   
   ~CRCIKingyo()
   {
      if(CheckPointer(m_long) == POINTER_DYNAMIC) delete m_long;
   }

   virtual void reset() override
   {
      m_long.reset();
      m_curr_zone = 0;
      m_curr_dur = 0;
      m_last_extreme_zone = 0;
      m_last_extreme_dur = 0;
      m_hit_k_up = 0;
      m_hit_k_dn = 0;
      m_hit_dot_up = false;
      m_hit_dot_dn = false;
      m_line_color_index = 0;
      m_init = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_hit_k_up = 0;      m_hit_k_dn = 0;
      m_hit_dot_up = false; m_hit_dot_dn = false;
      
      m_long.handle_bar(bar);
      if(!m_long.initialized()) return;
      m_init = true;

      double val = m_long.value();
      m_curr_val = val;

      if (val >= m_up) {
         m_line_color_index = 1; // 上の過熱圏（ColorIndex 1）
         if (m_curr_zone != 1) {
            // 下から上に到達した
            if (m_last_extreme_zone == -1) {
               m_hit_dot_up = true;
               // 下での張り付き本数が5本以上ならSELLの金魚
               if (m_last_extreme_dur >= 5) {
                  m_hit_k_dn = (m_last_extreme_dur >= 15) ? 3 : (m_last_extreme_dur >= 10) ? 2 : 1;
               }
            }
            m_curr_zone = 1;
            m_curr_dur = 1;
         } else {
            m_curr_dur++;
         }
         m_last_extreme_zone = 1;
         m_last_extreme_dur = m_curr_dur;
      }
      else if (val <= m_lo) {
         m_line_color_index = 2; // 下の過熱圏（ColorIndex 2）
         if (m_curr_zone != -1) {
            // 上から下に到達した
            if (m_last_extreme_zone == 1) {
               m_hit_dot_dn = true;
               // 上での張り付き本数が5本以上ならBUYの金魚
               if (m_last_extreme_dur >= 5) {
                  m_hit_k_up = (m_last_extreme_dur >= 15) ? 3 : (m_last_extreme_dur >= 10) ? 2 : 1;
               }
            }
            m_curr_zone = -1;
            m_curr_dur = 1;
         } else {
            m_curr_dur++;
         }
         m_last_extreme_zone = -1;
         m_last_extreme_dur = m_curr_dur;
      }
      else {
         m_line_color_index = 0; // 中立圏（ColorIndex 0）
         if (m_curr_zone != 0) {
            m_curr_zone = 0;
            m_curr_dur = 0;
         }
         // m_last_extreme_zone と m_last_extreme_dur はそのまま保持
      }
   }

   double v_long()   const { return m_init ? m_curr_val : EMPTY_VALUE; }

   int hit_k_up()    const { return m_hit_k_up; }
   int hit_k_dn()    const { return m_hit_k_dn; }
   bool hit_dot_up() const { return m_hit_dot_up; }
   bool hit_dot_dn() const { return m_hit_dot_dn; }
   
   int line_color()  const { return m_line_color_index; }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return EMPTY_VALUE; }
   virtual string name()        const override { return "Kingyo_LongOnly"; }
};

#endif
