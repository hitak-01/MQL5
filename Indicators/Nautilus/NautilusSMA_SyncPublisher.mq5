//+------------------------------------------------------------------+
//|                                     NautilusSMA_SyncPublisher.mq5|
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1

#property indicator_label1  "SMA Sync Publisher"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrYellow
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

input int PERIOD_VAL    = 14;
input int LOOKBACK_MINS = 500; // シンクロ開始（現在から何分前か, 0で全履歴）

#include <Nautilus/core.mqh>
#include <Nautilus/MTFTypes.mqh>
#include <Nautilus/MTFBundlePublisher.mqh>
#include <Nautilus/Indicators/SMARealtime.mqh>

// --- Global Variables ---
CMTFSynchronizer    *g_sync = NULL;
CMTFBundleProvider  *g_bp   = NULL;
CMTFBundlePublisher *g_pub  = NULL;
double               ExtMABuffer[];

// --- MA Actor ---
class MASyncActor : public Actor
{
private:
   CSMARealtime  *m_sma;

public:
   MASyncActor(int p) : Actor("MASyncActor")
   {
      m_sma = new CSMARealtime(p);
   }
   
   ~MASyncActor() { if(CheckPointer(m_sma) == POINTER_DYNAMIC) delete m_sma; }
   
   virtual void on_start() override
   {
      // 自身のチャートの時間軸のバーとティックを購読
      subscribe_bars(_Symbol, _Period);
      subscribe_ticks(_Symbol);
      subscribe_bundle_complete(_Symbol);
      
      // インジケータをレジストしてデータ転送を有効化
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_sma);
      register_indicator_for_ticks(_Symbol, m_sma);
   }

   // リアルタイム更新（ティック受信時）
   virtual void on_tick(const MqlTick &tick) override 
   { 
      if (m_sma.initialized())
         ExtMABuffer[0] = m_sma.value(); 
   }

   // 過去バー・確定バー更新
   virtual void on_bar(const Bar &bar) override { _draw_at(bar); }
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override { _draw_at(bar); }

   // Bundle全体の配信完了（上位足まで配信済み）
   virtual void on_bundle_complete(datetime time, bool historical) override 
   {
      // 必要に応じてここで統計の確定やログ出力を行う
     PrintFormat("[DEBUG] Bundle for %s at %s delivered (hist:%d)", _Symbol, TimeToString(time), historical);
   }

private:
   void _draw_at(const Bar &bar)
   {
      if (m_sma.initialized())
      {
         datetime bar_time = (datetime)bar.ts_event;
         int idx = iBarShift(_Symbol, _Period, bar_time, false);
         if(idx < 0) {
            //Alert(StringFormat("[ERROR] iBarShift failed! Sym:%s, TF:%s, Time:%s", _Symbol, EnumToString(_Period), TimeToString(bar_time)));
         } else if(idx < ArraySize(ExtMABuffer)) {
            double val = m_sma.value();
            ExtMABuffer[idx] = val;
            if(val <= 0.01) Alert(StringFormat("[DEBUG] MA=0! Time:%s, C:%f, idx:%d", TimeToString(bar_time), bar.close, idx));
         }
      }
   }
};

MASyncActor *g_actor = NULL;

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, ExtMABuffer, INDICATOR_DATA);
   ArraySetAsSeries(ExtMABuffer, true);
   ArrayInitialize(ExtMABuffer, EMPTY_VALUE);
   
   // 1. 同期・配信システムの初期化
   STFSelection tf_sel;
   tf_sel.use_m5 = false; tf_sel.use_m15 = false; 
   tf_sel.use_h1 = false; tf_sel.use_h4 = false;
   g_sync = new CMTFSynchronizer("MQLBasic\\CustomBarSync\\ProviderBar", false, tf_sel);
   g_bp   = new CMTFBundleProvider(g_sync, LOOKBACK_MINS);
   g_pub  = new CMTFBundlePublisher(g_bp);
   
   // 2. Actorの生成と開始
   g_actor = new MASyncActor(PERIOD_VAL); 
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
   
   // 1. バー同期と配信の実行（過去バーを含む）
   if(g_sync.UpdateAll())
      g_pub.Update();
   
   // 2. リアルタイムティックの配信
   MqlTick last_tick;
   if(SymbolInfoTick(_Symbol, last_tick))
      MessageBus::GetInstance().publish(TopicTicks(_Symbol), new CTick(last_tick, _Symbol));
   
   return(rates_total);
}
//+------------------------------------------------------------------+
