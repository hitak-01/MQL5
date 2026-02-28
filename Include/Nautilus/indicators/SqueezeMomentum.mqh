//+------------------------------------------------------------------+
//|                                             SqueezeMomentum.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "../core.mqh"

/**
 * CSqueezeMomentum
 * Squeeze Momentum Indicator (Nautilus版)
 *
 * John Carter の "TTM Squeeze" volatility indicator をベースにした
 * LazyBear の Pine Script 版からの移植。
 *
 * - Squeeze 判定 : BB が KC の内側に収まっている場合 squeeze ON
 * - Momentum     : close - avg(highest_high, lowest_low, KC_mid) を
 *                  linreg(period=lengthKC) で平滑化した値
 *
 * squeeze_on()  == true  → 黒/青ドット（爆発的動きの前兆）
 * squeeze_off() == true  → 灰色ドット（squeeze 解放）
 * momentum()            → ヒストグラム値（正=上、負=下）
 * momentum_rising()     → true なら明るい色（limegreen / red）
 */
class CSqueezeMomentum : public CIndicator
{
private:
   //--- パラメータ
   int      m_bb_period;     // Bollinger Bands 期間
   double   m_bb_mult;       // Bollinger Bands 乗数
   int      m_kc_period;     // Keltner Channel 期間
   double   m_kc_mult;       // Keltner Channel 乗数
   int      m_kc_atr_period; // KC ATR 期間
   int      m_kc_atr_shift;  // KC ATR シフト
   bool     m_kc_use_atr;    // KC: ATR 使用フラグ（false=High-Low）
   ENUM_MA_METHOD m_ma_method; // SMA または EMA


   //--- 必要なウィンドウ長
   int      m_window;        // MathMax(bb_period, kc_period, kc_atr_period)

   //--- BB 用リングバッファ（典型値 typical price）
   double   m_bb_prices[];
   int      m_bb_idx;
   double   m_bb_sum;
   int      m_bb_count;

   //--- KC 用 SMA リングバッファ（典型値）
   double   m_kc_prices[];
   int      m_kc_idx;
   double   m_kc_sum;
   int      m_kc_count;
   double   m_bb_ma;         // BB 中心線 現値
   double   m_kc_ma;         // KC 中心線 現値

   //--- KC ATR 用リングバッファ（ATR期間分）
   double   m_kc_atr_window[];
   int      m_kc_atr_idx;
   double   m_kc_atr_sum;
   int      m_kc_atr_count;
   double   m_kc_prev_close;

   //--- Shift 用の ATR 値履歴（atr_shift 分確保）
   double   m_kc_atr_history[];
   int      m_kc_atr_hist_idx;

   //--- Highest High / Lowest Low 用ウィンドウ（KC期間分）
   double   m_highs[];
   double   m_lows[];
   int      m_hl_idx;
   int      m_hl_count;

   //--- 線形回帰用ソース値リングバッファ（KC期間分）
   double   m_src[];         // close - avg
   int      m_src_idx;
   int      m_src_count;
   double   m_src_buf[];     // linreg 計算用一時展開バッファ

   //--- 状態
   bool     m_has_inputs;
   bool     m_initialized;
   int      m_bar_count;     // 全体カウント

   //--- 出力値
   double   m_momentum;
   double   m_momentum_prev;
   bool     m_squeeze_on;
   bool     m_squeeze_off;  // BB が KC より外側（解放）

   //-------------------------------------------------------------------
   // 内部ユーティリティ
   //-------------------------------------------------------------------

   // SMA を計算（リングバッファの合計 / カウント）
   double sma_val(const double &buf[], int count, int period, double sum)
   {
      if (count < period) return sum / count;
      return sum / period;
   }

   // リングバッファの最大値
   double ring_max(const double &buf[], int size, int count)
   {
      int n = (count < size) ? count : size;
      double mx = buf[0];
      for (int i = 1; i < n; i++) if (buf[i] > mx) mx = buf[i];
      return mx;
   }

   // リングバッファの最小値
   double ring_min(const double &buf[], int size, int count)
   {
      int n = (count < size) ? count : size;
      double mn = buf[0];
      for (int i = 1; i < n; i++) if (buf[i] < mn) mn = buf[i];
      return mn;
   }

   /**
    * 線形回帰値（最終値） — 時系列順（古い順）に格納されたバッファを想定
    * period 本を使って y の末端予測値を返す（LazyBear linreg と等価）
    */
   double linreg(const double &arr[], int period)
   {
      double sx = 0, sy = 0, sxy = 0, sxx = 0;
      for (int i = 0; i < period; i++)
      {
         double x = (double)i;
         double y = arr[i];
         sx  += x;
         sy  += y;
         sxx += x * x;
         sxy += x * y;
      }
      double denom = (period * sxx - sx * sx);
      if (denom == 0.0) return sy / period;
      double slope     = (period * sxy - sx * sy) / denom;
      double intercept = (sy - slope * sx) / period;
      // x = period-1 の点（最新値）
      return intercept + slope * (period - 1);
   }

   /**
    * リングバッファを時系列順（古→新）に一時バッファへ展開
    * m_src_buf[0]=oldest, m_src_buf[period-1]=newest
    */
   void expand_ring(const double &ring[], int ring_size, int ring_idx,
                    int count, double &out[], int period)
   {
      int n = (count < period) ? count : period;
      // 先頭（最も古い）インデックス
      // ring_idx は次に書き込む場所 → 最古は ring_idx % ring_size
      int start = ring_idx % ring_size;
      for (int i = 0; i < n; i++)
      {
         out[i] = ring[(start + i) % ring_size];
      }
   }

public:
   CSqueezeMomentum(int bb_period = 20, double bb_mult = 2.0,
                    int kc_period = 20, double kc_mult = 1.5,
                    bool kc_use_atr = true, int kc_atr_period = 0, int kc_atr_shift = 0,
                    ENUM_MA_METHOD method = MODE_SMA)
      : m_bb_period(bb_period), m_bb_mult(bb_mult),
        m_kc_period(kc_period), m_kc_mult(kc_mult),
        m_kc_atr_period(kc_atr_period > 0 ? kc_atr_period : kc_period),
        m_kc_atr_shift(kc_atr_shift >= 0 ? kc_atr_shift : 0),
        m_kc_use_atr(kc_use_atr), m_ma_method(method),
        m_bb_idx(0), m_bb_sum(0), m_bb_count(0), m_bb_ma(0),
        m_kc_idx(0), m_kc_sum(0), m_kc_count(0), m_kc_ma(0),
        m_kc_atr_idx(0), m_kc_atr_sum(0), m_kc_atr_count(0),
        m_kc_prev_close(0), m_kc_atr_hist_idx(0),
        m_hl_idx(0), m_hl_count(0),
        m_src_idx(0), m_src_count(0),
        m_has_inputs(false), m_initialized(false), m_bar_count(0),
        m_momentum(0), m_momentum_prev(0),
        m_squeeze_on(false), m_squeeze_off(false)
   {
      m_window = MathMax(bb_period, MathMax(kc_period, m_kc_atr_period));
      ArrayResize(m_bb_prices,      bb_period);
      ArrayResize(m_kc_prices,      kc_period);
      ArrayResize(m_kc_atr_window,  m_kc_atr_period);
      ArrayResize(m_kc_atr_history, m_kc_atr_shift + 1);
      ArrayResize(m_highs,          kc_period);
      ArrayResize(m_lows,           kc_period);
      ArrayResize(m_src,            kc_period);
      ArrayResize(m_src_buf,        kc_period);
      reset();
   }

   virtual void reset() override
   {
      ArrayFill(m_bb_prices,      0, m_bb_period,      0.0);
      ArrayFill(m_kc_prices,      0, m_kc_period,      0.0);
      ArrayFill(m_kc_atr_window,  0, m_kc_atr_period,  0.0);
      ArrayFill(m_kc_atr_history, 0, m_kc_atr_shift+1, 0.0);
      ArrayFill(m_highs,          0, m_kc_period,      0.0);
      ArrayFill(m_lows,           0, m_kc_period,      0.0);
      ArrayFill(m_src,            0, m_kc_period,      0.0);
      ArrayFill(m_src_buf,        0, m_kc_period,      0.0);
      m_bb_idx       = 0; m_bb_sum  = 0; m_bb_count  = 0; m_bb_ma = 0;
      m_kc_idx       = 0; m_kc_sum  = 0; m_kc_count  = 0; m_kc_ma = 0;
      m_kc_atr_idx   = 0; m_kc_atr_sum = 0; m_kc_atr_count = 0;
      m_kc_prev_close = 0; m_kc_atr_hist_idx = 0;
      m_hl_idx       = 0; m_hl_count  = 0;
      m_src_idx      = 0; m_src_count = 0;
      m_bar_count    = 0;
      m_momentum     = 0; m_momentum_prev = 0;
      m_squeeze_on   = false; m_squeeze_off = false;
      m_has_inputs   = false; m_initialized = false;
   }

   virtual void handle_bar(const Bar &bar) override
   {
      m_has_inputs = true;
      double high  = bar.high;
      double low   = bar.low;
      double close = bar.close;
      double typical = (high + low + close) / 3.0;

      //---------------------------------------------------------------
      // 1. Bollinger Bands 中心線 (純粋ロジック)
      //---------------------------------------------------------------
      if (m_ma_method == MODE_SMA)
      {
         m_bb_sum -= m_bb_prices[m_bb_idx];
         m_bb_prices[m_bb_idx] = typical;
         m_bb_sum += typical;
         m_bb_idx = (m_bb_idx + 1) % m_bb_period;
         if (m_bb_count < m_bb_period) m_bb_count++;
         m_bb_ma = m_bb_sum / m_bb_count;
      }
      else // MODE_EMA
      {
         // BB_prices は標準偏差計算のために常に更新
         m_bb_prices[m_bb_idx] = typical;
         m_bb_idx = (m_bb_idx + 1) % m_bb_period;
         if (m_bb_count < m_bb_period) m_bb_count++;
         
         double alpha = 2.0 / (m_bb_period + 1.0);
         if (m_bar_count == 0) m_bb_ma = typical;
         else m_bb_ma = (typical - m_bb_ma) * alpha + m_bb_ma;
      }

      double bb_std  = 0.0;
      if (m_bb_count >= m_bb_period)
      {
         double sq = 0.0;
         for (int i = 0; i < m_bb_period; i++)
         {
            double d = m_bb_prices[i] - m_bb_ma;
            sq += d * d;
         }
         bb_std = MathSqrt(sq / m_bb_period);
      }
      double bb_upper = m_bb_ma + m_bb_mult * bb_std;
      double bb_lower = m_bb_ma - m_bb_mult * bb_std;

      //---------------------------------------------------------------
      // 2. Keltner Channel 中心線 (純粋ロジック)
      //---------------------------------------------------------------
      if (m_ma_method == MODE_SMA)
      {
         m_kc_sum -= m_kc_prices[m_kc_idx];
         m_kc_prices[m_kc_idx] = typical;
         m_kc_sum += typical;
         m_kc_idx = (m_kc_idx + 1) % m_kc_period;
         if (m_kc_count < m_kc_period) m_kc_count++;
         m_kc_ma = m_kc_sum / m_kc_count;
      }
      else // MODE_EMA
      {
         m_kc_prices[m_kc_idx] = typical;
         m_kc_idx = (m_kc_idx + 1) % m_kc_period;
         if (m_kc_count < m_kc_period) m_kc_count++;
         
         double alpha = 2.0 / (m_kc_period + 1.0);
         if (m_bar_count == 0) m_kc_ma = typical;
         else m_kc_ma = (typical - m_kc_ma) * alpha + m_kc_ma;
      }

      // KC ATR（または High-Low）
      double range_val;
      if (m_kc_use_atr)
      {
         if (m_bar_count == 0)
            range_val = high - low;
         else
         {
            double tr1 = high - low;
            double tr2 = MathAbs(high - m_kc_prev_close);
            double tr3 = MathAbs(low  - m_kc_prev_close);
            range_val = MathMax(tr1, MathMax(tr2, tr3));
         }
      }
      else
      {
         range_val = high - low;
      }
      m_kc_atr_sum -= m_kc_atr_window[m_kc_atr_idx];
      m_kc_atr_window[m_kc_atr_idx] = range_val;
      m_kc_atr_sum += range_val;
      m_kc_atr_idx = (m_kc_atr_idx + 1) % m_kc_atr_period;
      if (m_kc_atr_count < m_kc_atr_period) m_kc_atr_count++;

      double kc_mid   = m_kc_ma;
      
      // ATR 確定値を履歴に保存（shift 参照用）
      if (m_kc_atr_count >= m_kc_atr_period)
      {
         double avg_range_now = m_kc_atr_sum / m_kc_atr_period;
         m_kc_atr_history[m_kc_atr_hist_idx] = avg_range_now;
         m_kc_atr_hist_idx = (m_kc_atr_hist_idx + 1) % (m_kc_atr_shift + 1);
      }

      // 十分なデータ（ATR履歴含む）が揃っていない場合は終了
      if (m_bb_count < m_bb_period || m_kc_count < m_kc_period || m_kc_atr_count < m_kc_atr_period) 
      {
         m_kc_prev_close = close;
         m_bar_count++;
         return;
      }

      // シフト済み ATR の取得
      int hist_size = m_kc_atr_shift + 1;
      int read_idx  = (m_kc_atr_hist_idx - 1 - m_kc_atr_shift + hist_size * 2) % hist_size;
      double kc_atr = m_kc_atr_history[read_idx];
      if (kc_atr <= 0.0)
      {
         m_kc_prev_close = close;
         m_bar_count++;
         return;
      }

      double kc_upper = kc_mid + m_kc_mult * kc_atr;
      double kc_lower = kc_mid - m_kc_mult * kc_atr;

      //---------------------------------------------------------------
      // 3. Highest High / Lowest Low（KC期間）
      //---------------------------------------------------------------
      m_highs[m_hl_idx] = high;
      m_lows [m_hl_idx] = low;
      m_hl_idx = (m_hl_idx + 1) % m_kc_period;
      if (m_hl_count < m_kc_period) m_hl_count++;

      double hh = ring_max(m_highs, m_kc_period, m_hl_count);
      double ll = ring_min(m_lows,  m_kc_period, m_hl_count);

      //---------------------------------------------------------------
      // 4. Source 値 = close - avg(avg(hh,ll), kc_mid)
      //    （LazyBear Pine Script と同一式）
      //---------------------------------------------------------------
      double avg_hl  = (hh + ll) / 2.0;
      double avg_mid = (avg_hl + kc_mid) / 2.0;
      double src_val = close - avg_mid;

      // ソース値をリングバッファへ追加（古→新 の順で展開できるよう管理）
      m_src[m_src_idx] = src_val;
      m_src_idx = (m_src_idx + 1) % m_kc_period;
      if (m_src_count < m_kc_period) m_src_count++;

      m_kc_prev_close = close;
      m_bar_count++;

      //---------------------------------------------------------------
      // 5. 十分なデータが揃ったら出力を計算
      //---------------------------------------------------------------
      if (m_bb_count < m_bb_period || m_kc_count < m_kc_period) return;

      // Squeeze 判定
      m_squeeze_on  = (bb_lower > kc_lower) && (bb_upper < kc_upper);
      m_squeeze_off = (bb_lower < kc_lower) && (bb_upper > kc_upper);

      // 線形回帰モメンタム
      expand_ring(m_src, m_kc_period, m_src_idx, m_src_count, m_src_buf, m_kc_period);
      m_momentum_prev = m_momentum;
      m_momentum = linreg(m_src_buf, m_src_count < m_kc_period ? m_src_count : m_kc_period);

      m_initialized = true;
   }

   virtual void handle_tick(const MqlTick &tick) override {}

   virtual bool   has_inputs()   const override { return m_has_inputs; }
   virtual bool   initialized()  const override { return m_initialized; }
   virtual double value()        const override { return m_momentum; }
   virtual string name()         const override { return "SqueezeMomentum"; }

   // --- 出力プロパティ ---
   double momentum()       const { return m_momentum; }
   double momentum_prev()  const { return m_momentum_prev; }
   bool   squeeze_on()     const { return m_squeeze_on; }
   bool   squeeze_off()    const { return m_squeeze_off; }
   bool   no_squeeze()     const { return !m_squeeze_on && !m_squeeze_off; }

   /**
    * ヒストグラム色インデックス（参照元準拠）
    *   0 = limegreen  (正値 & 上昇)
    *   1 = green      (正値 & 下降)
    *   2 = red        (負値 & 下降)
    *   3 = maroon     (負値 & 上昇)
    */
   int momentum_color() const
   {
      if (m_momentum >= 0)
         return (m_momentum >= m_momentum_prev) ? 0 : 1;
      else
         return (m_momentum <= m_momentum_prev) ? 2 : 3;
   }

   /**
    * ライン色インデックス
    *   0 = dodgerblue (squeeze なし)
    *   1 = black      (squeeze ON)
    *   2 = gray       (squeeze OFF)
    */
   int squeeze_color() const
   {
      if (m_squeeze_on)  return 1;
      if (m_squeeze_off) return 2;
      return 0;
   }
};
