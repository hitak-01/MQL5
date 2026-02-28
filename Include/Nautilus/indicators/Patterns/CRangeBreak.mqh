#ifndef __C_RANGE_BREAK_MQH__
#define __C_RANGE_BREAK_MQH__

#include "../Indicator.mqh"
#include "../SqueezeMomentum.mqh"
#include "../OscZig/CPriceZigZag.mqh"

enum ENUM_RANGE_STATE {
   STATE_SQUEEZE,
   STATE_WAIT,
   STATE_BREAK
};

/**
 * CRangeBreak
 * CSqueezeMomentum を使用してスクイーズ状態を監視し、
 * 期間中の最小幅をベースにしたブレイクアウトと ZigZag カウントを行うロジック。
 */
class CRangeBreak : public CIndicator
{
private:
   CSqueezeMomentum* m_sqz;
   CPriceZigZag*     m_zig;

   ENUM_RANGE_STATE  m_state;
   int               m_count;
   
   datetime          m_squeeze_start;
   double            m_min_width;
   double            m_fixed_upper;
   double            m_fixed_lower;
   
   double            m_break_lvl_up;
   double            m_break_lvl_down;
   
   double            m_bb_mult;     // ブレイクレベル = BB幅 * bb_mult
   double            m_zig_mult;    // ZigZag閾値 = BB幅 * zig_mult
   double            m_tracking_val; 
   bool              m_init;

public:
   CRangeBreak(int bb_p, double bb_k, int kc_p, double kc_m, bool kc_atr, double bb_m, double zig_m,
               int atr_p = 0, int atr_s = 0, ENUM_MA_METHOD method = MODE_SMA) 
      : m_bb_mult(bb_m), m_zig_mult(zig_m), m_state(STATE_SQUEEZE), m_count(0), 
        m_squeeze_start(0), m_min_width(DBL_MAX), m_init(false)
   {
      m_sqz = new CSqueezeMomentum(bb_p, bb_k, kc_p, kc_m, kc_atr, atr_p, atr_s, method);
      m_zig = new CPriceZigZag(0.001); // STATE_BREAK進入時に動的設定
      reset();
   }

   ~CRangeBreak()
   {
      delete m_sqz; delete m_zig;
   }

   virtual void reset() override
   {
      m_sqz.reset(); m_zig.reset();
      m_state = STATE_SQUEEZE;
      m_count = 0;
      m_squeeze_start = 0;
      m_min_width = DBL_MAX;
      m_fixed_upper = 0; m_fixed_lower = 0;
      m_break_lvl_up = 0; m_break_lvl_down = 0;
      m_tracking_val = EMPTY_VALUE;
      m_init = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_sqz.handle_bar(bar);
      m_zig.handle_bar(bar);

      if (!m_sqz.initialized()) return;
      m_init = true;

      datetime time = (datetime)(bar.ts_init / 1000000000LL);
      bool is_squeeze = m_sqz.squeeze_on();

      switch(m_state) {
         case STATE_SQUEEZE:
            if (is_squeeze) {
               if (m_squeeze_start == 0) m_squeeze_start = time;
               
               double current_width = m_sqz.bb_upper() - m_sqz.bb_lower();
               if (current_width < m_min_width) {
                  m_min_width = current_width;
                  m_fixed_upper = m_sqz.bb_upper();
                  m_fixed_lower = m_sqz.bb_lower();
               }
            } else {
               if (m_squeeze_start != 0) {
                  m_state = STATE_WAIT;
                  double offset = m_min_width * m_bb_mult;
                  m_break_lvl_up = m_fixed_upper + offset;
                  m_break_lvl_down = m_fixed_lower - offset;
               }
            }
            break;

         case STATE_WAIT:
            if (bar.close > m_break_lvl_up || bar.close < m_break_lvl_down) {
               m_state = STATE_BREAK;
               m_count = 1;
               m_tracking_val = bar.close;
               m_zig.reset();
               m_zig.set_threshold(m_min_width * m_zig_mult);
               
               int init_dir = (bar.close > m_break_lvl_up) ? 1 : -1;
               m_zig.initialize_peak(bar, init_dir);
            } else if (is_squeeze) {
               m_state = STATE_SQUEEZE;
               m_squeeze_start = time;
               m_min_width = m_sqz.bb_upper() - m_sqz.bb_lower();
               m_fixed_upper = m_sqz.bb_upper();
               m_fixed_lower = m_sqz.bb_lower();
            }
            break;

         case STATE_BREAK:
            if (is_squeeze) {
               // カウント中に再度スクイーズになった場合は、新しいレンジとしてリセット
               m_state = STATE_SQUEEZE;
               m_count = 0;
               m_squeeze_start = time;
               m_min_width = m_sqz.bb_upper() - m_sqz.bb_lower();
               m_fixed_upper = m_sqz.bb_upper();
               m_fixed_lower = m_sqz.bb_lower();
               m_break_lvl_up = 0;
               m_break_lvl_down = 0;
               m_zig.reset(); 
            } else if (m_zig.new_peak_occurred()) {
               m_count++;
               if (m_count > 3) {
                  reset();
               }
            } else {
               m_tracking_val = bar.close;
            }
            break;
      }
   }

   ENUM_RANGE_STATE state() const { return m_state; }
   int    count()  const { return m_count; }
   double upper()  const { return m_fixed_upper; }
   double lower()  const { return m_fixed_lower; }
   double break_up() const { return m_break_lvl_up; }
   double break_dn() const { return m_break_lvl_down; }
   bool   is_break_up() const { return (m_state == STATE_BREAK && m_tracking_val > m_break_lvl_up); }
   datetime squeeze_start() const { return m_squeeze_start; }
   double tracking() const { return m_tracking_val; }
   
   bool     zig_new_peak()  const { return m_zig.new_peak_occurred(); }
   double   zig_peak_val()  const { return m_zig.last_peak_value(); }
   datetime zig_peak_time() const { return m_zig.last_peak_time(); }
   int      zig_peak_dir()  const { return m_zig.last_peak_dir(); }

   virtual bool initialized() const override { return m_init; }
   virtual double value()       const override { return (double)m_state; }
   virtual string name()        const override { return "RangeBreakLogic"; }
};

#endif
