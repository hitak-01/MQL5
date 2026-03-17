//+------------------------------------------------------------------+
//|                               TestRCIRealtime_PendingTest.mq5   |
//|                       Pending あり/なし を比較するテスト用         |
//|                                                                  |
//|  【目的】                                                          |
//|   USE_PENDING = true  → 通常通りキューに積んでリトライ              |
//|   USE_PENDING = false → idx==-1 のときは即スキップ（ドロップ）      |
//|   二つを並べてチャートに貼り付け、描画抜けの差を観察する              |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Test"
#property link      ""
#property version   "1.00"
#property indicator_separate_window
#property indicator_minimum -100
#property indicator_maximum 100
#property indicator_buffers 5
#property indicator_plots   3

//--- plot RCI (Confirmed)
#property indicator_label1  "RCI Confirmed"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrAquamarine, clrPink
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- plot Dots
#property indicator_label2  "RCI Dots"
#property indicator_type2   DRAW_COLOR_ARROW
#property indicator_color2  clrOrangeRed, clrDodgerBlue
#property indicator_style2  STYLE_SOLID
#property indicator_width2  3

//--- plot RCI (Realtime Live)
#property indicator_label3  "RCI Live"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrYellow
#property indicator_style3  STYLE_DOT
#property indicator_width3  1

//--- Inputs
input int  PERIOD_VAL  = 14;

//--- Pending 動作の切り替え
//    true  → idx==-1 のバーをキューに積んで後でリトライ（元の動作）
//    false → idx==-1 のときは描画をスキップ（ドロップ）して何もしない
input bool USE_PENDING = true;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/RCIRealtime.mqh>

// Global variables
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

double       RCIBuffer[];
double       ColorBuffer[];
double       DotBuffer[];
double       DotColorBuffer[];
double       LiveBuffer[];

//+------------------------------------------------------------------+
//| Pending 描画1件を保持するデータクラス                               |
//| USE_PENDING==false の場合は一切使われない                           |
//+------------------------------------------------------------------+
class CPendingDraw : public CObject
{
public:
   datetime time;
   double   rci;
   int      clr_idx;
   bool     is_up;
   bool     is_down;
   CPendingDraw(datetime t, double r, int c, bool u, bool d)
      : time(t), rci(r), clr_idx(c), is_up(u), is_down(d) {}
};

//+------------------------------------------------------------------+
//| RCI Strategy                                                      |
//+------------------------------------------------------------------+
class RCIRealtimeStrategy : public Actor
{
private:
   CRCIRealtime  *m_rci;
   CArrayObj      m_pending_draws;   // USE_PENDING==false なら常に空
   bool           m_use_pending;

   // Pending キューの通算カウント（ログ用）
   int            m_queued_total;
   int            m_dropped_total;
   int            m_flushed_total;

public:
   RCIRealtimeStrategy(int p, bool use_pending) : Actor("RCIRealtime")
   {
      m_rci         = new CRCIRealtime(p);
      m_use_pending = use_pending;
      m_queued_total  = 0;
      m_dropped_total = 0;
      m_flushed_total = 0;
      m_pending_draws.FreeMode(true);
   }

   ~RCIRealtimeStrategy()
   {
      if(CheckPointer(m_rci) == POINTER_DYNAMIC) delete m_rci;
      m_pending_draws.Clear();
   }

   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      subscribe_ticks(_Symbol);

      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_rci);
      register_indicator_for_ticks(_Symbol, m_rci);

      request_bars(bt, 100000);

      PrintFormat("[PendingTest] USE_PENDING=%s  PERIOD=%d",
                  m_use_pending ? "TRUE" : "FALSE", PERIOD_VAL);
   }

   virtual void on_tick(const MqlTick &tick) override
   {
      _retry_pending();
      _draw_live();
   }

   virtual void on_bar(const Bar &bar) override
   {
      _draw_historical(bar);
      _retry_pending();
   }

   virtual void on_historical_data(const Bar &bar, string sender_id = "") override
   {
      _draw_historical(bar);
   }

private:
   //-------------------------------------------------------------
   // 確定バーの描画エントリポイント
   //-------------------------------------------------------------
   void _draw_historical(const Bar &bar)
   {
      if(m_rci.initialized())
      {
         datetime time_sec = (datetime)(bar.ts_event / 1000000000LL);
         _draw_at_time(time_sec, m_rci.value(), m_rci.get_color_index(),
                       m_rci.is_crossover_up(), m_rci.is_crossover_down());
      }
   }

   //-------------------------------------------------------------
   // 実際の描画：バーが存在するかどうかで分岐
   //-------------------------------------------------------------
   void _draw_at_time(datetime time_sec, double rci_val, int color_idx,
                      bool is_up, bool is_down)
   {
      int idx      = iBarShift(_Symbol, _Period, time_sec, false);
      int buf_size = ArraySize(RCIBuffer);

      if(idx >= 0 && idx < buf_size)
      {
         // --- 正常描画 ---
         RCIBuffer[idx]    = rci_val;
         ColorBuffer[idx]  = color_idx;
         LiveBuffer[idx]   = EMPTY_VALUE;

         if(is_up)
         {
            DotBuffer[idx]      = rci_val;
            DotColorBuffer[idx] = 1;
         }
         else if(is_down)
         {
            DotBuffer[idx]      = rci_val;
            DotColorBuffer[idx] = 0;
         }
         else
         {
            DotBuffer[idx]      = EMPTY_VALUE;
            DotColorBuffer[idx] = EMPTY_VALUE;
         }
      }
      else if(idx < 0)
      {
         //==========================================================
         // idx < 0：バーがチャートに存在しない（通常は -1）
         //==========================================================

         // どちらのモードでも必ずアラートを発火
         Alert(StringFormat("[PendingTest] idx=%d  time=%s  rci=%.2f  USE_PENDING=%s",
                            idx, TimeToString(time_sec), rci_val,
                            m_use_pending ? "ON" : "OFF"));

         if(m_use_pending)
         {
            // [Pending あり] → キューに積んでリトライ待ち
            m_pending_draws.Add(new CPendingDraw(time_sec, rci_val, color_idx, is_up, is_down));
            m_queued_total++;

            static int q_log = 0;
            if(q_log++ < 10)
               PrintFormat("[PendingTest][PENDING] Queued %s  total_queued=%d",
                           TimeToString(time_sec), m_queued_total);
         }
         else
         {
            // [Pending なし] → 即スキップ（この時刻の描画は永久に失われる）
            m_dropped_total++;

            static int d_log = 0;
            if(d_log++ < 10)
               PrintFormat("[PendingTest][DROP]    Dropped %s  total_dropped=%d",
                           TimeToString(time_sec), m_dropped_total);
         }
      }
      // idx < -1 や buf_size 超過は無視
   }

   //-------------------------------------------------------------
   // Pending キューをリトライ（USE_PENDING==false なら常に空）
   //-------------------------------------------------------------
   void _retry_pending()
   {
      if(m_pending_draws.Total() == 0) return;

      int buf_size = ArraySize(RCIBuffer);
      for(int i = m_pending_draws.Total() - 1; i >= 0; i--)
      {
         CPendingDraw *pd  = (CPendingDraw*)m_pending_draws.At(i);
         int           idx = iBarShift(_Symbol, _Period, pd.time, false);

         if(idx >= 0 && idx < buf_size)
         {
            RCIBuffer[idx]   = pd.rci;
            ColorBuffer[idx] = pd.clr_idx;

            if(pd.is_up)
            {
               DotBuffer[idx]      = pd.rci;
               DotColorBuffer[idx] = 1;
            }
            else if(pd.is_down)
            {
               DotBuffer[idx]      = pd.rci;
               DotColorBuffer[idx] = 0;
            }
            else
            {
               DotBuffer[idx]      = EMPTY_VALUE;
               DotColorBuffer[idx] = EMPTY_VALUE;
            }

            m_flushed_total++;
            static int f_log = 0;
            if(f_log++ < 10)
               PrintFormat("[PendingTest][FLUSH]   Flushed %s  total_flushed=%d",
                           TimeToString(pd.time), m_flushed_total);

            m_pending_draws.Delete(i); // Delete AFTER using 'pd'
         }
      }
   }

   //-------------------------------------------------------------
   // ライブ（未確定バー）の描画
   //-------------------------------------------------------------
   void _draw_live()
   {
      if(m_rci.initialized())
      {
         LiveBuffer[0] = m_rci.live_value();
         LiveBuffer[1] = (ArraySize(RCIBuffer) > 1) ? RCIBuffer[1] : LiveBuffer[0];

         RCIBuffer[0]      = EMPTY_VALUE;
         ColorBuffer[0]    = EMPTY_VALUE;
         DotBuffer[0]      = EMPTY_VALUE;
         DotColorBuffer[0] = EMPTY_VALUE;
      }
   }
};

RCIRealtimeStrategy *g_actor = NULL;

//+------------------------------------------------------------------+
int OnInit()
{
   PrintFormat(">>> RCI PendingTest START (USE_PENDING=%s) <<<",
               USE_PENDING ? "TRUE" : "FALSE");

   SetIndexBuffer(0, RCIBuffer,      INDICATOR_DATA);
   SetIndexBuffer(1, ColorBuffer,    INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2, DotBuffer,      INDICATOR_DATA);
   SetIndexBuffer(3, DotColorBuffer, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(4, LiveBuffer,     INDICATOR_DATA);

   ArraySetAsSeries(RCIBuffer,      true);
   ArraySetAsSeries(ColorBuffer,    true);
   ArraySetAsSeries(DotBuffer,      true);
   ArraySetAsSeries(DotColorBuffer, true);
   ArraySetAsSeries(LiveBuffer,     true);

   PlotIndexSetInteger(1, PLOT_ARROW, 159);

   IndicatorSetInteger(INDICATOR_LEVELS, 3);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 0,  80.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, -80.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 2,   0.0);

   // インジケーター名にモードを表示
   string short_name = StringFormat("RCI_PendingTest [Period=%d] [Pending=%s]",
                                    PERIOD_VAL, USE_PENDING ? "ON" : "OFF");
   IndicatorSetString(INDICATOR_SHORTNAME, short_name);

   g_trader      = new Trader();
   g_data_client = new DataClient();

   g_actor = new RCIRealtimeStrategy(PERIOD_VAL, USE_PENDING);
   g_trader.add_actor(g_actor);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_trader     != NULL) { delete g_trader;      g_trader      = NULL; }
   if(g_data_client != NULL) { delete g_data_client; g_data_client = NULL; }
   MessageBus::ReleaseInstance();
}

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double   &open[],
                const double   &high[],
                const double   &low[],
                const double   &close[],
                const long     &tick_volume[],
                const long     &volume[],
                const int      &spread[])
{
   if(g_trader == NULL) return 0;
   static bool s_started = false;
   if(!s_started) { g_trader.start(); s_started = true; }
   g_trader.handle_tick();
   return(rates_total);
}
//+------------------------------------------------------------------+
