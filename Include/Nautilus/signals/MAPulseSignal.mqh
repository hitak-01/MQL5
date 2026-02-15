//+------------------------------------------------------------------+
//|                                             MAPulseSignal.mqh    |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_MA_PULSE_SIGNAL_MQH
#define NAUTILUS_MA_PULSE_SIGNAL_MQH

#include <nautilus/Signal.mqh>
#include <nautilus/signals/MATrendSignal.mqh>

/**
 * CMAPulseSignal
 * 長期トレンドに対して短期が逆に動いている（押し目/戻り）状態を判定する
 * CCombinedSignalをベースとした複合シグナル。
 */
class CMAPulseSignal : public CCombinedSignal
{
private:
   CMATrendSignal *m_long_ma;
   CMATrendSignal *m_short_ma;

public:
   /**
    * コンストラクタ
    * @param long_period  長期MA期間
    * @param short_period 短期MA期間
    */
   CMAPulseSignal(int long_period, int short_period)
   {
      m_long_ma = new CMATrendSignal(long_period);
      m_short_ma = new CMATrendSignal(short_period);

      // CCombinedSignalのロジックを構成
      // 長期方向が正(1)、短期方向が負(-1) の時を Upシグナルとする
      this.addSymmetrySignal(m_long_ma, 1);
      this.addSymmetrySignal(m_short_ma, -1);
   }

   // デストラクタで個別に消す必要はない 
   // (CCombinedSignal::m_dependencies が FreeMode(true) で保持しているため)

   virtual string name() const override 
   { 
      return StringFormat("MAPulseSignal(%s, %s)", m_long_ma.name(), m_short_ma.name()); 
   }
};

#endif
