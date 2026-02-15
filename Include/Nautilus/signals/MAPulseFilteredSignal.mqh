//+------------------------------------------------------------------+
//|                                     MAPulseFilteredSignal.mqh    |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_MA_PULSE_FILTERED_SIGNAL_MQH
#define NAUTILUS_MA_PULSE_FILTERED_SIGNAL_MQH

#include <nautilus/Signal.mqh>
#include <nautilus/signals/MAPulseSignal.mqh>
#include <nautilus/signals/MATrendSignal.mqh>

/**
 * CMAPulseFilteredSignal
 * MAPulseSignalをさらにMAの長期トレンドでフィルタリングしたシグナル。
 * シグナルの入れ子構造（Nested Combined Signal）の実装例。
 */
class CMAPulseFilteredSignal : public CCombinedSignal
{
private:
   CMAPulseSignal *m_pulse;
   CMATrendSignal *m_filter_ma;

public:
   /**
    * コンストラクタ
    * @param pulse_long_p  Pulse内の長期MA期間 (例: 25)
    * @param pulse_short_p Pulse内の短期MA期間 (例: 5)
    * @param filter_ma_p   全体のトレンドフィルタMA期間 (例: 100)
    */
   CMAPulseFilteredSignal(int pulse_long_p, int pulse_short_p, int filter_ma_p)
   {
      m_pulse = new CMAPulseSignal(pulse_long_p, pulse_short_p);
      m_filter_ma = new CMATrendSignal(filter_ma_p);

      // 1. 対称条件としてPulseシグナルを追加 (Pulse=1を期待)
      addSymmetrySignal(m_pulse, 1);
       addSymmetrySignal(m_filter_ma, 1);
      // 2. フィルタ条件として長期MAトレンドを追加 (フィルタMA=1を期待)
      //addFilterSignal(m_filter_ma, 1);
   }

   virtual string name() const override 
   { 
      return "MAPulseFilteredSignal(" + m_pulse.name() + " + Filter:" + m_filter_ma.name() + ")"; 
   }
};

#endif
