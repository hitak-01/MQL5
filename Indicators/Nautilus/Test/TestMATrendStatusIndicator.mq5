//+------------------------------------------------------------------+
//|                                   TestMATrendStatusIndicator.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_separate_window 
#property indicator_buffers 0
#property indicator_plots   0

#include <nautilus/core.mqh>
#include <nautilus/Trader_Backfill.mqh>
#include <nautilus/DataClient.mqh>
#include <nautilus/signals/MATrendSignal.mqh>
#include <MQLBasic/Visualization/StatusPainter.mqh>
#include <MQLBasic/Visualization/SlotLabelPainter.mqh>

//--- global strategy instance
Trader     *g_trader      = NULL;
DataClient *g_data_client = NULL;

// Actor to verify MATrendSignal with Backfill and StatusPainter
class MATrendStatusActor : public Actor
{
private:
   CMATrendSignal    *m_signal;
   CStatusPainter    *m_dots;
   CSlotLabelPainter *m_labels;
   string             m_row_names[1];

public:
   MATrendStatusActor(int ma_period) : Actor("MATrendStatusActor", PERIOD_CURRENT) 
   {
      // 1. シグナルの生成
      m_signal = new CMATrendSignal(ma_period);
      
      // 2. ウィンドウIDの特定、ペインターの初期化
      // 注意: サブウィンドウがまだ作成されていない可能性があるため、Resolveが必要な場合があるが
      // インジケーターのOnInit時点では通常作成済み。
      int sub_win = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL) - 1;
      m_dots = new CStatusPainter("MATrend-", 1, sub_win);
      m_labels = new CSlotLabelPainter("MATrend-L-", 1, sub_win);
      
      m_row_names[0] = StringFormat("MA(%d) Trend", ma_period);
      m_labels.SetLabels(m_row_names);
   }

   virtual ~MATrendStatusActor()
   {
      if(CheckPointer(m_signal) == POINTER_DYNAMIC) delete m_signal;
      if(CheckPointer(m_dots) == POINTER_DYNAMIC) delete m_dots;
      if(CheckPointer(m_labels) == POINTER_DYNAMIC) delete m_labels;
   }

   virtual void on_start() override
   {
      // インジケーターの登録
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_signal);
      
      // データ購読
      subscribe_bars(_Symbol, _Period);
      
      // --- バックフィルのリクエスト ---
      // TestRCIRealtimeと同様に、過去100本分のバーをリクエスト
      Print("[Actor] Requesting 100 historical bars for backfill...");
      request_bars(bt, 100);
      
      PrintFormat("[Actor] Registered MATrendSignal and subscribed to %s %s", _Symbol, EnumToString(_Period));
   }

/*   // 過去データの受信
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override
   {
      _draw_status(bar);
   }*/

   // リアルタイムデータの受信
   virtual void on_bar(const Bar &bar) override
   {
      _draw_status(bar);
      // レイアウト更新（リサイズ対応）
      if(CheckPointer(m_labels) != POINTER_INVALID) m_labels.UpdateLayout();
   }
   
   virtual void on_tick(const MqlTick &tick) override
   {
      // ティックごとにラベル位置を更新
      if(CheckPointer(m_labels) != POINTER_INVALID) m_labels.UpdateLayout();
   }

private:
   void _draw_status(const Bar &bar)
   {
      if(!m_signal.initialized()) return;

      // シグナルの値を取得 (1: Up, -1: Down, 0: None)
      int sig_val = (int)m_signal.value();
      
      color col = clrGray;
      if(sig_val == 1) col = clrLime;
      else if(sig_val == -1) col = clrRed;
      
      // ドットの描画
      datetime time_sec = (datetime)(bar.ts_event / 1000000000LL);
      m_dots.Draw(0, time_sec, col);
   }
};

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   Print(">>> MATrend Status Indicator Starting (with Backfill) <<<");
   
   // サブウィンドウのスケール固定
   IndicatorSetDouble(INDICATOR_MINIMUM, 0.0);
   IndicatorSetDouble(INDICATOR_MAXIMUM, 1.0);

   g_trader = new Trader();
   g_data_client = new DataClient(); // 過去データ取得に必要
   
   // Actorの初期化 (MA期間14)
   MATrendStatusActor *actor = new MATrendStatusActor(14);
   g_trader.add_actor(actor);
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_trader != NULL)
   {
     //g_trader.stop();
      delete g_trader;
      g_trader = NULL;
   }
   if(g_data_client != NULL)
   {
      delete g_data_client;
      g_data_client = NULL;
   }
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
   if(g_trader == NULL) return 0;

   static bool s_started = false;
   if(!s_started) 
   { 
      g_trader.start(); 
      s_started = true; 
   }

   g_trader.handle_tick();
   return(rates_total);
}
