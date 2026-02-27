#ifndef __C_RANGE_BREAK_MQH__
#define __C_RANGE_BREAK_MQH__

#include "../Indicator.mqh"
#include "../BollingerBands.mqh"
#include "../KeltnerChannel.mqh"
#include "../ATR.mqh"
#include "../OscZig/CPriceZigZag.mqh"

enum ENUM_RANGE_STATE {
   STATE_SQUEEZE,
   STATE_WAIT,
   STATE_BREAK
};

/**
 * CRangeBreak
 * 期間中の最小BB幅を追跡し、ブレイク時に即座にカウントを開始するロジック。
 */
class CRangeBreak : public CIndicator
{
private:
   CBollingerBands*  m_bb;
   CKeltnerChannel*  m_kc;
   CATR*             m_atr;
   CPriceZigZag*     m_zig;

   ENUM_RANGE_STATE  m_state;
   int               m_count;
   
   datetime          m_squeeze_start;
   double            m_min_width;
   double            m_fixed_upper;
   double            m_fixed_lower;
   
   double            m_break_lvl_up;
   double            m_break_lvl_down;
   
   double            m_atr_mult;
   double            m_bb_mult;
   double            m_tracking_val; 
   bool              m_init;

public:
   CRangeBreak(int period, double bb_k, double kc_mult, double atr_m, double bb_m, double zig_t) 
      : m_atr_mult(atr_m), m_bb_mult(bb_m), m_state(STATE_SQUEEZE), m_count(0), 
        m_squeeze_start(0), m_min_width(DBL_MAX), m_init(false)
   {
      m_bb = new CBollingerBands(period, bb_k);
      m_kc = new CKeltnerChannel(period, kc_mult, MODE_EMA, true);
      m_atr = new CATR(period);
      m_zig = new CPriceZigZag(zig_t);
      reset();
   }

   ~CRangeBreak()
   {
      delete m_bb; delete m_kc; delete m_atr; delete m_zig;
   }

   virtual void reset() override
   {
      m_bb.reset(); m_kc.reset(); m_atr.reset(); m_zig.reset();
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
      m_bb.handle_bar(bar);
      m_kc.handle_bar(bar);
      m_atr.handle_bar(bar);
      m_zig.handle_bar(bar);

      if (!m_bb.initialized() || !m_kc.initialized() || !m_atr.initialized()) return;
      m_init = true;

      datetime time = (datetime)(bar.ts_init / 1000000000LL);
      bool is_squeeze = (m_bb.upper() < m_kc.upper() && m_bb.lower() > m_kc.lower());

      switch(m_state) {
         case STATE_SQUEEZE:
            if (is_squeeze) {
               if (m_squeeze_start == 0) m_squeeze_start = time;
               
               // 期間中「最小」のBB幅を常に記録
               double current_width = m_bb.upper() - m_bb.lower();
               if (current_width < m_min_width) {
                  m_min_width = current_width;
                  m_fixed_upper = m_bb.upper();
                  m_fixed_lower = m_bb.lower();
               }
            } else {
               // スクイーズ終了 -> WAITへ
               if (m_squeeze_start != 0) {
                  m_state = STATE_WAIT;
                  double offset = MathMax(m_atr.value() * m_atr_mult, m_min_width * m_bb_mult);
                  m_break_lvl_up = m_fixed_upper + offset;
                  m_break_lvl_down = m_fixed_lower - offset;
               }
            }
            break;

         case STATE_WAIT:
            if (bar.close > m_break_lvl_up || bar.close < m_break_lvl_down) {
               m_state = STATE_BREAK;
               m_count = 1; // ブレイクと同時にカウント1開始
               m_tracking_val = bar.close;
               m_zig.reset(); // カウント管理のためZigZagをこの瞬間にリフレッシュ
            } else if (is_squeeze) {
               m_state = STATE_SQUEEZE;
            }
            break;

         case STATE_BREAK:
            if (m_zig.new_peak_occurred()) {
               m_count++;
               if (m_count > 3) {
                  reset(); // 全てリセットして次のスクイーズ待ちへ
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
   datetime squeeze_start() const { return m_squeeze_start; }
   double tracking() const { return m_tracking_val; }

   virtual bool initialized() const override { return m_init; }
   virtual double value()       const override { return (double)m_state; }
   virtual string name()        const override { return "RangeBreakLogic"; }
};

#endif
