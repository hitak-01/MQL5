#ifndef __C_RANGE_BREAK_RATIO_MQH__
#define __C_RANGE_BREAK_RATIO_MQH__

#include "../Indicator.mqh"
#include "../SqueezeMomentumRatio.mqh"
#include "../OscZig/CPriceZigZag.mqh"

#ifndef __ENUM_RANGE_STATE_DEFINED__
#define __ENUM_RANGE_STATE_DEFINED__
enum ENUM_RANGE_STATE {
   STATE_SQUEEZE = 0,
   STATE_WAIT = 1,
   STATE_BREAK = 2
};
#endif

#ifndef __ENUM_BREAK_SOURCE_DEFINED__
#define __ENUM_BREAK_SOURCE_DEFINED__
enum ENUM_BREAK_SOURCE {
   BREAK_SOURCE_CLOSE,
   BREAK_SOURCE_HIGHLOW
};
#endif

/**
 * CRangeBreakRatio
 * 比率ベースのスクイーズ判定を使用してレンジブレイクを検出
 */
class CRangeBreakRatio : public CIndicator
{
private:
   CSqueezeMomentumRatio* m_sqz;
   CPriceZigZag*          m_zig;

   ENUM_RANGE_STATE  m_state;
   ENUM_BREAK_SOURCE m_break_source;
   int               m_count;
   
   datetime          m_squeeze_start;
   double            m_min_width;
   double            m_fixed_upper;
   double            m_fixed_lower;
   
   double            m_break_lvl_up;
   double            m_break_lvl_down;
   
   double            m_bb_mult;
   double            m_zig_mult;
   double            m_tracking_val; 
   bool              m_is_up; // ブレイク方向を固定
   bool              m_init;

public:
   CRangeBreakRatio(int bb_p, double bb_k, int kc_p, double kc_m, bool kc_atr, double bb_m, double zig_m,
                    int atr_p = 0, int atr_s = 0, ENUM_MA_METHOD method = MODE_SMA, double ratio_thresh = 1.0,
                    ENUM_BREAK_SOURCE break_src = BREAK_SOURCE_CLOSE) 
      : m_bb_mult(bb_m), m_zig_mult(zig_m), m_state(STATE_SQUEEZE), m_break_source(break_src), m_count(0), 
        m_squeeze_start(0), m_min_width(DBL_MAX), m_is_up(false), m_init(false)
   {
      m_sqz = new CSqueezeMomentumRatio(bb_p, bb_k, kc_p, kc_m, kc_atr, atr_p, atr_s, method, ratio_thresh);
      m_zig = new CPriceZigZag(0.001);
      reset();
   }

   ~CRangeBreakRatio()
   {
      if (CheckPointer(m_sqz) == POINTER_DYNAMIC) delete m_sqz;
      if (CheckPointer(m_zig) == POINTER_DYNAMIC) delete m_zig;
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
      m_is_up = false;
      m_init = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_sqz.handle_bar(bar);
      m_zig.handle_bar(bar);

      if (!m_init && m_sqz.initialized()) m_init = true;
      if (!m_init) return;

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
            } else if (m_squeeze_start != 0) {
               m_state = STATE_WAIT;
               double offset = m_min_width * m_bb_mult;
               m_break_lvl_up = m_fixed_upper + offset;
               m_break_lvl_down = m_fixed_lower - offset;
            }
            break;

         case STATE_WAIT:
         {
            bool is_broken = false;
            double tracking_p = bar.close;
            bool direction_up = false;
            
            if (m_break_source == BREAK_SOURCE_CLOSE) {
               if (bar.close > m_break_lvl_up) { is_broken = true; direction_up = true; }
               else if (bar.close < m_break_lvl_down) { is_broken = true; direction_up = false; }
            } else {
               if (bar.high > m_break_lvl_up) { is_broken = true; direction_up = true; tracking_p = bar.high; }
               else if (bar.low < m_break_lvl_down) { is_broken = true; direction_up = false; tracking_p = bar.low; }
            }

            if (is_broken) {
               m_state = STATE_BREAK;
               m_count = 1;
               m_is_up = direction_up; // ブレイク方向を初回に固定
               m_tracking_val = tracking_p;
               m_zig.reset();
               m_zig.set_threshold(m_min_width * m_zig_mult);
               m_zig.initialize_peak(bar, m_is_up ? 1 : -1);
            } else if (is_squeeze) {
               m_state = STATE_SQUEEZE;
               m_squeeze_start = time;
               m_min_width = m_sqz.bb_upper() - m_sqz.bb_lower();
               m_fixed_upper = m_sqz.bb_upper();
               m_fixed_lower = m_sqz.bb_lower();
            }
            break;
         }

         case STATE_BREAK:
            if (is_squeeze) {
               m_state = STATE_SQUEEZE;
               m_count = 0;
               m_squeeze_start = time;
               m_min_width = m_sqz.bb_upper() - m_sqz.bb_lower();
               m_fixed_upper = m_sqz.bb_upper();
               m_fixed_lower = m_sqz.bb_lower();
               m_break_lvl_up = 0; m_break_lvl_down = 0;
               m_zig.reset(); 
            } else if (m_zig.new_peak_occurred()) {
               m_count++;
               if (m_count > 3) reset();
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
   bool   is_break_up() const { return m_is_up; } // 固定された方向を返す
   datetime squeeze_start() const { return m_squeeze_start; }
   double tracking() const { return m_tracking_val; }
   
   bool     zig_new_peak()  const { return m_zig.new_peak_occurred(); }
   double   zig_peak_val()  const { return m_zig.last_peak_value(); }
   datetime zig_peak_time() const { return m_zig.last_peak_time(); }
   int      zig_peak_dir()  const { return m_zig.last_peak_dir(); }

   virtual bool   initialized() const override { return m_init; }
   virtual double value()       const override { return (double)m_state; }
   virtual string name()        const override { return "RangeBreakRatio"; }
};

#endif
