#ifndef __C_SQUEEZE_MOMENTUM_RATIO_MQH__
#define __C_SQUEEZE_MOMENTUM_RATIO_MQH__

#include "SqueezeMomentum.mqh"

/**
 * CSqueezeMomentumRatio
 * 境界の包摂関係ではなく、幅の比率で Squeeze を判定するバージョン。
 * squeeze_on() : (BB Width / KC Width) <= Threshold
 */
class CSqueezeMomentumRatio : public CSqueezeMomentum
{
private:
   double m_sqz_threshold;
   double m_current_ratio;

public:
   CSqueezeMomentumRatio(int bb_period = 20, double bb_mult = 2.0,
                         int kc_period = 20, double kc_mult = 1.5,
                         bool kc_use_atr = true, int kc_atr_period = 0, int kc_atr_shift = 0,
                         ENUM_MA_METHOD method = MODE_SMA, double threshold = 1.0)
      : CSqueezeMomentum(bb_period, bb_mult, kc_period, kc_mult, kc_use_atr, kc_atr_period, kc_atr_shift, method),
        m_sqz_threshold(threshold), m_current_ratio(0)
   {}

   virtual void handle_bar(const Bar &bar) override
   {
      CSqueezeMomentum::handle_bar(bar);
      
      if (!CSqueezeMomentum::initialized()) return;

      double bb_w = bb_upper() - bb_lower();
      double kc_w = kc_upper() - kc_lower();
      
      if (kc_w > 0)
         m_current_ratio = bb_w / kc_w;
      else
         m_current_ratio = 100.0; // 極端に大きい値

      // 比率ベースでの判定上書き
      m_squeeze_on  = (m_current_ratio <= m_sqz_threshold);
      m_squeeze_off = (m_current_ratio > m_sqz_threshold);
   }

   double squeeze_ratio() const { return m_current_ratio; }
   void   set_threshold(double val) { m_sqz_threshold = val; }
};

#endif
