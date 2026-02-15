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

// --- Helper for Pending Draws (TestRCIRealtimeより引用) ---
class CPendingDraw : public CObject
{
public:
   datetime time;
   color    col;
   CPendingDraw(datetime t, color c) : time(t), col(c) {}
};

// Actor to verify MATrendSignal with Backfill and StatusPainter
class MATrendStatusActor : public Actor
{
private:
   CMATrendSignal    *m_signal;
   CStatusPainter    *m_dots;
   CSlotLabelPainter *m_labels;
   string             m_row_names[1];
   CArrayObj          m_pending_draws; // チャート未ロード時の再試行用

public:
   MATrendStatusActor(int ma_period) : Actor("MATrendStatusActor", PERIOD_CURRENT) 
   {
      m_signal = new CMATrendSignal(ma_period);
      m_pending_draws.FreeMode(true);
      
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
      m_pending_draws.Clear();
   }

   virtual void on_start() override
   {
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_signal);
      subscribe_bars(_Symbol, _Period);
      
      // 過去100本をリクエスト
      request_bars(bt, 100);
   }

   virtual void on_historical_data(const Bar &bar, string sender_id = "") override
   {
      _draw_status(bar);
   }

   virtual void on_bar(const Bar &bar) override
   {
      _draw_status(bar);
      _retry_pending(); // 溜まっていた過去分を描画
      if(CheckPointer(m_labels) != POINTER_INVALID) m_labels.UpdateLayout();
   }
   
   virtual void on_tick(const MqlTick &tick) override
   {
      _retry_pending(); // ティックでも再試行
      if(CheckPointer(m_labels) != POINTER_INVALID) m_labels.UpdateLayout();
   }

private:
   void _draw_status(const Bar &bar)
   {
      if(!m_signal.initialized()) return;

      int sig_val = (int)m_signal.value();
      color col = (sig_val == 1) ? clrLime : (sig_val == -1 ? clrRed : clrGray);
      datetime time_sec = (datetime)(bar.ts_event / 1000000000LL);
      
      // チャート上のバー位置を確認 (TestRCIRealtimeのロジック)
      int idx = iBarShift(_Symbol, _Period, time_sec, false);
      if(idx == -1)
      {
         // まだチャートにバーがない場合はキューに入れる
         m_pending_draws.Add(new CPendingDraw(time_sec, col));
      }
      else
      {
         m_dots.Draw(0, time_sec, col);
      }
   }

   void _retry_pending()
   {
      if(m_pending_draws.Total() == 0) return;
      
      for(int i = m_pending_draws.Total() - 1; i >= 0; i--)
      {
         CPendingDraw *pd = (CPendingDraw*)m_pending_draws.At(i);
         int idx = iBarShift(_Symbol, _Period, pd.time, false);
         
         if(idx != -1)
         {
            m_dots.Draw(0, pd.time, pd.col);
            m_pending_draws.Delete(i);
         }
      }
   }
};

//+------------------------------------------------------------------+
int OnInit()
{
   IndicatorSetDouble(INDICATOR_MINIMUM, 0.0);
   IndicatorSetDouble(INDICATOR_MAXIMUM, 1.0);
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   g_trader.add_actor(new MATrendStatusActor(14));
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(g_trader != NULL) { delete g_trader; g_trader = NULL; }
   if(g_data_client != NULL) { delete g_data_client; g_data_client = NULL; }
   MessageBus::ReleaseInstance();
}

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
{
   if(g_trader == NULL) return 0;
   static bool s_started = false;
   if(!s_started) { g_trader.start(); s_started = true; }
   g_trader.handle_tick();
   return(rates_total);
}
