//+------------------------------------------------------------------+
//|                                     NautilusPivot_SyncPublisher.mq5|
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 9
#property indicator_plots   5

#property indicator_label1  "PP"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrBlue

#property indicator_label2  "R1"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOrange

#property indicator_label3  "R2"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrRed

#property indicator_label4  "S1"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrTeal

#property indicator_label5  "S2"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrGreen //---

#property indicator_label6  "M1"
#property indicator_type6   DRAW_NONE
#property indicator_label7  "M2"
#property indicator_type7   DRAW_NONE
#property indicator_label8  "M3"
#property indicator_type8   DRAW_NONE
#property indicator_label9  "M4"
#property indicator_type9   DRAW_NONE

input bool InpShowMLevels = false;
input int  InpLookbackMins = 500000;

#include <Nautilus/core.mqh>
#include <Nautilus/MTFTypes.mqh>
#include <Nautilus/MTFBundlePublisher.mqh>
#include <Nautilus/indicators/PivotChannel.mqh>

// --- Global Variables ---
CMTFSynchronizer    *g_sync = NULL;
CMTFBundleProvider  *g_bp   = NULL;
CMTFBundlePublisher *g_pub  = NULL;

double PPBuffer[], R1Buffer[], R2Buffer[], S1Buffer[], S2Buffer[];
double M1Buffer[], M2Buffer[], M3Buffer[], M4Buffer[];

// --- Helper Prototypes ---
int _GetPeriodMask(ENUM_TIMEFRAMES tf);

// --- Pivot Actor ---
class PivotSyncActor : public Actor
{
private:
   CPivotChannel *m_pivot;

public:
   PivotSyncActor() : Actor("PivotSyncActor")
   {
      m_pivot = new CPivotChannel();
   }
   
   ~PivotSyncActor() { if(CheckPointer(m_pivot) == POINTER_DYNAMIC) delete m_pivot; }
   
   virtual void on_start() override
   {
      // 自身のチャートの時間軸と日足(D1)を購読
      subscribe_bars(_Symbol, _Period);
      subscribe_bars(_Symbol, PERIOD_D1);
      
      // 同期完了通知も購読（デバッグ用）
      subscribe_bundle_complete(_Symbol);
   }

   // 過去データの受信
  
 virtual void on_bar(const Bar &bar) override { _handle_data(bar); };
   virtual void on_historical_data(const Bar &bar, string sender_id = ""){_handle_data(bar);};
   
   // 同期完了（バンドル配信終了）時の処理
   virtual void on_bundle_complete(datetime time, bool historical) override 
   {
      // 必要に応じてここで追加のデバッグやフラッシュ処理を行う
      PrintFormat("[DEBUG] Bundle for %s at %s delivered (hist:%d)", _Symbol, TimeToString(time), historical);
   }

private:
   void _handle_data(const Bar &bar)
   {
      // 日足データならPivot計算へ
      if(bar.bar_type.timeframe == PERIOD_D1)
      {
         m_pivot.handle_bar(bar);
      }
      // 現在のチャート足ならバッファへ描画
      else if(bar.bar_type.timeframe == (int)_Period)
      {
         _draw_at(bar);
      }
   }

   void _draw_at(const Bar &bar)
   {
      if (!m_pivot.initialized()) return;

      datetime bar_time = (datetime)bar.ts_event;
      PivotLevels levels;
      
      // 当日の開始時刻に基づきPivotレベルを取得
      if(!m_pivot.get_levels_for_time(bar_time, levels)) return;

      int idx = g_sync.GetBarShift(_Period, bar_time);
      if(idx < 0 || idx >= ArraySize(PPBuffer)) return;

      PPBuffer[idx] = levels.pp;
      R1Buffer[idx] = levels.r1;
      R2Buffer[idx] = levels.r2;
      S1Buffer[idx] = levels.s1;
      S2Buffer[idx] = levels.s2;
      M1Buffer[idx] = levels.m1;
      M2Buffer[idx] = levels.m2;
      M3Buffer[idx] = levels.m3;
      M4Buffer[idx] = levels.m4;
   }
};

PivotSyncActor *g_actor = NULL;

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   
   SetIndexBuffer(0, PPBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, R1Buffer, INDICATOR_DATA);
   SetIndexBuffer(2, R2Buffer, INDICATOR_DATA);
   SetIndexBuffer(3, S1Buffer, INDICATOR_DATA);
   SetIndexBuffer(4, S2Buffer, INDICATOR_DATA);
   SetIndexBuffer(5, M1Buffer, INDICATOR_DATA);
   SetIndexBuffer(6, M2Buffer, INDICATOR_DATA);
   SetIndexBuffer(7, M3Buffer, INDICATOR_DATA);
   SetIndexBuffer(8, M4Buffer, INDICATOR_DATA);
   
   ArraySetAsSeries(PPBuffer, true);
   ArraySetAsSeries(R1Buffer, true);
   ArraySetAsSeries(R2Buffer, true);
   ArraySetAsSeries(S1Buffer, true);
   ArraySetAsSeries(S2Buffer, true);
   ArraySetAsSeries(M1Buffer, true);
   ArraySetAsSeries(M2Buffer, true);
   ArraySetAsSeries(M3Buffer, true);
   ArraySetAsSeries(M4Buffer, true);

   if(InpShowMLevels)
   {
      for(int i=5; i<=8; i++) 
      {
         PlotIndexSetInteger(i, PLOT_DRAW_TYPE, DRAW_LINE);
         PlotIndexSetInteger(i, PLOT_LINE_STYLE, STYLE_DASH);
         PlotIndexSetInteger(i, PLOT_LINE_COLOR, clrGold);
      }
   }

   // 1. 同期・配信システムの初期化 (BundleProviderのハブとしてM1が必須のため追加)
   int tf_mask = _GetPeriodMask(_Period) | TF_D1 | TF_M1;
   g_sync = new CMTFSynchronizer("MQLBasic\\CustomBarSync\\ProviderBar", false, tf_mask);
   g_bp   = new CMTFBundleProvider(g_sync);//InpLookbackMins
   g_pub  = new CMTFBundlePublisher(g_bp);
   
   // 2. Actorの生成と開始
   g_actor = new PivotSyncActor(); 
   g_actor.on_start();
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Deinitialization                                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_sync  != NULL) { delete g_sync;  g_sync  = NULL; }
   if(g_bp    != NULL) { delete g_bp;    g_bp    = NULL; }
   if(g_pub   != NULL) { delete g_pub;   g_pub   = NULL; }
   if(g_actor != NULL) { delete g_actor; g_actor = NULL; }
   MessageBus::ReleaseInstance();
}

//+------------------------------------------------------------------+
//| Calculation                                                      |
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
   if(g_pub == NULL) return 0;
   
   // バー同期とBundle配信の実行
   if(g_sync.UpdateAll())
      g_pub.Update();
   
   return(rates_total);
}

// --- Helper ---
int _GetPeriodMask(ENUM_TIMEFRAMES tf)
{
   switch(tf)
   {
      case PERIOD_M1:  return TF_M1;
      case PERIOD_M5:  return TF_M5;
      case PERIOD_M15: return TF_M15;
      case PERIOD_H1:  return TF_H1;
      case PERIOD_H4:  return TF_H4;
      case PERIOD_D1:  return TF_D1;
   }
   return TF_ALL;
}
