//+------------------------------------------------------------------+
//|                                   NautilusSMA_ColorSeparated.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
// 【重要】MQL5の仕様上、#propertyはインクルードではなく、
// プログラム種別を判定させるためメインファイルに直接記述しています。
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   1

#property indicator_label1  "Nautilus Color SMA"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrSlateGray, clrOrange // [0]:履歴(灰色), [1]:ライブ(オレンジ)
#property indicator_width1  2

#include "../Include/Nautilus/Trader.mqh"
#include "../Include/Nautilus/Indicators/SMA.mqh"
#include "../Include/Nautilus/Visualization/IndicatorProvider.mqh"

// --- input parameters
input int InpPeriod = 20; // SMA Period

// --- indicator buffers
double BufferSMA[];   // データ用
double BufferColor[]; // 色指定用インデックス

/**
 * CSMAParityIndicatorActor
 * 計算ロジックをカプセル化したアクター。
 */
class CSMAParityIndicatorActor : public CActor
{
private:
   CSMA* m_indicator;

public:
   CSMAParityIndicatorActor(int period) : CActor("VisualizerActor")
   {
      m_indicator = new CSMA(period);
      subscribe_bars(_Symbol);
      
      // インジケーターを登録して、履歴バー(historical=true)も計算対象にする
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_indicator);
   }
   
   ~CSMAParityIndicatorActor()
   {
      if(CheckPointer(m_indicator) == POINTER_DYNAMIC) delete m_indicator;
   }

   virtual void on_bar(const Bar &bar) override {}

   double value() const { return m_indicator.value(); }
   bool   initialized() const { return m_indicator.initialized(); }
   void   reset() { m_indicator.reset(); }
};

// --- グローバル管理
CIndicatorDataProvider*   G_PROVIDER = NULL; // 注入担当
CSMAParityIndicatorActor* G_ACTOR    = NULL; // 計算担当

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   // バッファ登録
   SetIndexBuffer(0, BufferSMA, INDICATOR_DATA);
   SetIndexBuffer(1, BufferColor, INDICATOR_COLOR_INDEX);
   
   // ProviderとActorのセットアップ
   G_PROVIDER = new CIndicatorDataProvider(_Symbol, _Period);
   G_ACTOR    = new CSMAParityIndicatorActor(InpPeriod);
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(CheckPointer(G_PROVIDER) == POINTER_DYNAMIC) delete G_PROVIDER;
   if(CheckPointer(G_ACTOR) == POINTER_DYNAMIC) delete G_ACTOR;
   
   MessageBus::ReleaseInstance();
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(rates_total < InpPeriod) return(0);

   int start = prev_calculated;
   if(start == 0)
   {
      G_ACTOR.reset();
   }
   else
   {
      // 再現性のためのフル・ロール
      G_ACTOR.reset();
      start = 0;
   }

   for(int i = start; i < rates_total; i++)
   {
      // 1. 判定: 最後のバー以外は履歴(historical)として扱う
      bool historical = (i < rates_total - 1);
      
      // 2. 注入: Providerを通じてBusへパブリッシュ（同期処理）
      G_PROVIDER.inject(i, time, open, high, low, close, tick_volume, historical);
      
      // 3. 反映: 計算結果の書き込みと、フラグに基づいた色の設定
      if(G_ACTOR.initialized())
      {
         BufferSMA[i] = G_ACTOR.value();
         // 履歴データなら 0 (灰色)、ライブなら 1 (オレンジ)
         BufferColor[i] = historical ? 0.0 : 1.0;
      }
      else
      {
         BufferSMA[i] = EMPTY_VALUE;
         BufferColor[i] = 0.0;
      }
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
