//+------------------------------------------------------------------+
//|                                              MATrendSignal.mqh   |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_MA_TREND_SIGNAL_MQH
#define NAUTILUS_MA_TREND_SIGNAL_MQH

#include <nautilus/Signal.mqh>
#include <nautilus/indicators/SMA.mqh>

/**
 * CMATrendSignal
 * 
 * NautilusフレームワークのCSignalをベースとした実装。
 * 既存のSMAインジケータを依存関係として追加し、
 * 前回の値と比較してトレンド（Up/Down）を判定します。
 */
class CMATrendSignal : public CSignal
{
private:
   CIndicator*       m_ma;           // 依存するMAインジケータ
   double            m_prev_ma;      // 1本前のMA値
    double            m_current_ma; 

public:
   /**
    * コンストラクタ
    * @param period  SMAの期間
    */
   CMATrendSignal(int period) : m_prev_ma(0), m_current_ma(0)
   {
      m_ma = new CSMA(period);
      // NautilusのSignalクラスに依存関係を登録
      // FreeMode(true)により、デストラクタで自動的に削除される
      add_dependency(m_ma);
   }

   virtual void reset() override
   {
      CSignal::reset();
      m_prev_ma = 0;
      m_current_ma = 0;
   }

   /**
    * handle_barのオーバーライド
    * 更新される前に「1本前」の値をキャプチャし、その後に親の更新を実行する。
    */
   virtual void      on_bar(const Bar &bar) override
   {
      // 1. 更新前の値を「前回の値」として保持
        m_prev_ma = m_current_ma;
      m_current_ma= m_ma.value();
   


   }

   /**
    * CSignalの仮想メソッド実装
    */
   virtual bool      isUpSignal(const Bar &bar) override
   {
      if(!m_ma.initialized() || m_prev_ma == 0) return false;
      return m_ma.value() > m_prev_ma;
   }

   virtual bool      isDownSignal(const Bar &bar) override
   {
      if(!m_ma.initialized() || m_prev_ma == 0) return false;
      return m_ma.value() < m_prev_ma;
   }

   // --- 基本プロパティ ---
   virtual string    name() const override { return "MATrendSignal(" + m_ma.name() + ")"; }
   virtual bool      has_inputs() const override { return true; }
   virtual bool      initialized() const override { return m_ma.initialized() && m_prev_ma != 0; }
};

#endif
