//+------------------------------------------------------------------+
//|                                              KeltnerChannel.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * CKeltnerChannel
 * Keltner Channel implementation (Confirmed Bars Only).
 * Middle: Configurable Smoothing (Default EMA) of Typical Price (High+Low+Close)/3.0
 * Range: ATR (True Range) or Average Range (High-Low)
 * Upper: Middle + (Multiplier * Range)
 * Lower: Middle - (Multiplier * Range)
 *
 * atr_period : ATR の平均化期間（0 = Middle と同じ period を使用）
 * atr_shift  : ATR のシフト（0=当期, 1=1本前, ...）
 */
class CKeltnerChannel : public CIndicator
{
private:
   int               m_period;       // Middle MA 期間
   double            m_multiplier;
   ENUM_MA_METHOD    m_ma_method;
   bool              m_use_atr;
   int               m_atr_period;   // ATR 平均化期間
   int               m_atr_shift;    // ATR シフト（0=当期）
   
   // Internal state
   double            m_ma_middle;
   double            m_prev_close;
   double            m_range_ma_sum; 
   
   // Ring Buffer for Range (ATR period 分確保)
   double            m_range_window[];
   int               m_range_idx;
   int               m_range_count;  // ATR用カウント
   
   // Shift 用の ATR 値履歴（atr_shift 分確保）
   double            m_atr_history[];
   int               m_atr_hist_idx;
   
   // Ring Buffer for Middle MA if it's SMA
   double            m_middle_window[];
   int               m_middle_idx;
   double            m_middle_sum;
   
   int               m_count;        // Middle MA 用カウント
   bool              m_initialized;
   bool              m_has_inputs;
   
   // Output values
   double            m_middle_val;
   double            m_upper_val;
   double            m_lower_val;

   double calculate_range(const Bar &bar)
   {
      if (m_use_atr)
      {
         if (m_count == 0) return bar.high - bar.low;
         double tr1 = bar.high - bar.low;
         double tr2 = MathAbs(bar.high - m_prev_close);
         double tr3 = MathAbs(bar.low - m_prev_close);
         return MathMax(tr1, MathMax(tr2, tr3));
      }
      else
      {
         return bar.high - bar.low;
      }
   }

public:
   // atr_period=0 の場合は period と同じ値を使用
   // atr_shift=0  の場合はシフトなし（当期 ATR を使用）
   CKeltnerChannel(int period, double multiplier, ENUM_MA_METHOD method = MODE_EMA, bool use_atr = true,
                   int atr_period = 0, int atr_shift = 0)
      : m_period(period), m_multiplier(multiplier), m_ma_method(method), m_use_atr(use_atr),
        m_atr_period(atr_period > 0 ? atr_period : period),
        m_atr_shift(atr_shift >= 0 ? atr_shift : 0),
        m_ma_middle(0), m_prev_close(0), m_range_ma_sum(0),
        m_range_idx(0), m_range_count(0), m_atr_hist_idx(0),
        m_middle_idx(0), m_middle_sum(0), m_count(0), m_initialized(false), m_has_inputs(false)
   {
      ArrayResize(m_range_window, m_atr_period);
      ArrayResize(m_middle_window, m_period);
      // shift 用履歴: shift=0 でも最低1個確保
      ArrayResize(m_atr_history, m_atr_shift + 1);
      reset();
   }

   virtual void reset() override
   {
      ArrayFill(m_range_window,  0, m_atr_period,       0.0);
      ArrayFill(m_middle_window, 0, m_period,            0.0);
      ArrayFill(m_atr_history,   0, m_atr_shift + 1,    0.0);
      m_range_idx    = 0;
      m_range_count  = 0;
      m_atr_hist_idx = 0;
      m_middle_idx   = 0;
      m_middle_sum   = 0;
      m_count        = 0;
      m_ma_middle    = 0;
      m_prev_close   = 0;
      m_range_ma_sum = 0;
      m_initialized  = false;
      m_has_inputs   = false;
      m_middle_val   = 0;
      m_upper_val    = 0;
      m_lower_val    = 0;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;
      double typical = (bar.high + bar.low + bar.close) / 3.0;
      double range_val = calculate_range(bar);
      
      // Update Middle MA
      if (m_ma_method == MODE_SMA)
      {
         m_middle_sum -= m_middle_window[m_middle_idx];
         m_middle_window[m_middle_idx] = typical;
         m_middle_sum += typical;
         m_middle_idx = (m_middle_idx + 1) % m_period;
         m_ma_middle = m_middle_sum / (m_count < m_period ? m_count + 1 : m_period);
      }
      else // MODE_EMA
      {
         double alpha = 2.0 / (m_period + 1.0);
         if (m_count == 0)
            m_ma_middle = typical;
         else
            m_ma_middle = (typical - m_ma_middle) * alpha + m_ma_middle;
      }
      
      // Update Range MA（ATR 用独立リングバッファ・純粋 SMA ロジック）
      m_range_ma_sum -= m_range_window[m_range_idx];
      m_range_window[m_range_idx] = range_val;
      m_range_ma_sum += range_val;
      m_range_idx = (m_range_idx + 1) % m_atr_period;
      if (m_range_count < m_atr_period) m_range_count++;
      
      if (m_count < m_period + m_atr_shift + 1) m_count++;
      m_prev_close = bar.close;
      
      // 1. ATR の現在値を取得 (SMA/EMA 切替にかかわらず独立計算)
      double avg_range_now = 0;
      if (m_range_count >= m_atr_period)
         avg_range_now = m_range_ma_sum / m_atr_period;

      // 2. ATR を履歴バッファに保存（シフト参照用）
      m_atr_history[m_atr_hist_idx] = avg_range_now;
      m_atr_hist_idx = (m_atr_hist_idx + 1) % (m_atr_shift + 1);

      // 3. バンド計算（期間および履歴が十分な場合のみ）
      if (m_count >= m_period && m_range_count >= m_atr_period)
      {
         // 履歴インデックス m_atr_hist_idx は「次に書き込む場所」であるため、
         // 最新データは (m_atr_hist_idx - 1) にある。
         // shift 分だけ古いデータは (m_atr_hist_idx - 1 - m_atr_shift) にある。
         int hist_size = m_atr_shift + 1;
         int read_idx  = (m_atr_hist_idx - 1 - m_atr_shift + hist_size * 10) % hist_size;
         double avg_range = m_atr_history[read_idx];

         // 履歴値が 0 であればまだ初期化中
         if (avg_range <= 0.0) return;

         m_initialized  = true;
         m_middle_val   = m_ma_middle;
         m_upper_val    = m_middle_val + (m_multiplier * avg_range);
         m_lower_val    = m_middle_val - (m_multiplier * avg_range);
      }
   }

   virtual void handle_tick(const MqlTick &tick) override {}

   virtual bool      has_inputs() const override { return m_has_inputs; }
   virtual bool      initialized() const override { return m_initialized; }
   virtual double    value() const override { return m_middle_val; }
   virtual string    name() const override { return "KeltnerChannel"; }
   
   double upper() const { return m_upper_val; }
   double middle() const { return m_middle_val; }
   double lower() const { return m_lower_val; }
};
