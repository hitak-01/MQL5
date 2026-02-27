#ifndef __C_RCI_REVERSAL_MQH__
#define __C_RCI_REVERSAL_MQH__

#include <Nautilus/Indicators/Indicator.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>

class CRCIReversal : public CIndicator
{
private:
   CRCILimitZigZag* m_long;
   CRCILimitZigZag* m_short;
   
   double           m_long_ob_lvl;
   double           m_short_dev_lvl;
   double           m_short_ret_lvl;
   double           m_min_diff;
   
   int              m_state; // 1: Upper Diverge, -1: Lower Diverge, 0: None
   
   bool             m_hit_turn_up;
   bool             m_hit_turn_dn;
   double           m_val_turn;
   datetime         m_time_turn;
   
   bool             m_hit_ret_up;
   bool             m_hit_ret_dn;
   double           m_val_ret;
   
   bool             m_init;

public:
   CRCIReversal(int lp, int sp, double szt, double l_ob, double s_dev, double s_ret, double min_diff, double u, double lo) 
      : m_long_ob_lvl(l_ob), m_short_dev_lvl(s_dev), m_short_ret_lvl(s_ret), m_min_diff(min_diff),
        m_state(0), m_hit_turn_up(false), m_hit_turn_dn(false), m_hit_ret_up(false), m_hit_ret_dn(false), m_init(false)
   {
      m_long = new CRCILimitZigZag(lp, 15.0, u, lo);
      m_short = new CRCILimitZigZag(sp, szt, u, lo);
   }
   
   ~CRCIReversal()
   {
      if(CheckPointer(m_long) == POINTER_DYNAMIC) delete m_long;
      if(CheckPointer(m_short) == POINTER_DYNAMIC) delete m_short;
   }

   virtual void reset() override
   {
      m_long.reset();
      m_short.reset();
      m_state = 0;
      m_init = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_hit_turn_up = false; m_hit_turn_dn = false;
      m_hit_ret_up = false; m_hit_ret_dn = false;
      
      m_long.handle_bar(bar);
      m_short.handle_bar(bar);
      if(!m_long.initialized() || !m_short.initialized()) return;
      m_init = true;

      double lv = m_long.value();
      double sv = m_short.value();
      
      bool sp_peak = m_short.new_peak_occurred();
      int  sp_dir  = sp_peak ? m_short.reversal_event().new_direction : 0;

      if (lv >= m_long_ob_lvl) {
         if (m_state <= 0) m_state = 1;
      } else if (lv <= -m_long_ob_lvl) {
         if (m_state >= 0) m_state = -1;
      }
      
      // キャンセル条件：長期がニュートラルライン(0)を割る
      if (m_state > 0 && lv < 0.0) m_state = 0;
      if (m_state < 0 && lv > 0.0) m_state = 0;

      // 乖離（ダイバージェンス）の開始判定
      if (m_state == 1 && sv <= -m_short_dev_lvl) {
         m_state = 2; // 上のOBから乖離開始
      } else if (m_state == -1 && sv >= m_short_dev_lvl) {
         m_state = -2; // 下のOBから乖離開始
      }

      // 乖離中の反転および帰還の判定
      if (m_state == 2) {
         if (sp_peak && sp_dir == 1) { // 乖離中にショートが反転（底打ち）
            if (MathAbs(m_short.last_peak_value() - lv) >= m_min_diff) {
               m_hit_turn_up = true;
               m_time_turn = m_short.reversal_event().time;
               m_val_turn = m_short.last_peak_value();
            }
         }
         if (sv >= m_short_ret_lvl) { // 過熱圏に帰還完了
            m_hit_ret_up = true;
            m_val_ret = sv;
            m_state = 1; // 連続発生に備えてOB状態へ戻る
         }
      } 
      else if (m_state == -2) {
         if (sp_peak && sp_dir == -1) { // 乖離中にショートが反転（天井打ち）
            if (MathAbs(m_short.last_peak_value() - lv) >= m_min_diff) {
               m_hit_turn_dn = true;
               m_time_turn = m_short.reversal_event().time;
               m_val_turn = m_short.last_peak_value();
            }
         }
         if (sv <= -m_short_ret_lvl) { // 過熱圏に帰還完了
            m_hit_ret_dn = true;
            m_val_ret = sv;
            m_state = -1; // 連続発生に備えてOB状態へ戻る
         }
      }
   }

   int      state() const { return (m_state == 2) ? 1 : (m_state == -2) ? -1 : 0; }
   double   v_long() const { return m_long.value(); }
   double   v_short() const { return m_short.value(); }
   
   bool     hit_turn_up() const { return m_hit_turn_up; }
   bool     hit_turn_dn() const { return m_hit_turn_dn; }
   double   val_turn()    const { return m_val_turn; }
   datetime time_turn()   const { return m_time_turn; }
   
   bool     hit_ret_up() const { return m_hit_ret_up; }
   bool     hit_ret_dn() const { return m_hit_ret_dn; }
   double   val_ret()    const { return m_val_ret; }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return EMPTY_VALUE; }
   virtual string name()        const override { return "Reversal"; }
};

#endif
