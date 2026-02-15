//+------------------------------------------------------------------+
//|                                  TestNestedCombinedSignal.mq5    |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.01"
#property indicator_separate_window 
#property indicator_buffers 0
#property indicator_plots   0

#include <nautilus/core.mqh>
#include <nautilus/Trader_Backfill.mqh>
#include <nautilus/DataClient.mqh>
#include <nautilus/signals/MAPulseFilteredSignal.mqh>
#include <MQLBasic/Visualization/StatusPainter.mqh>
#include <MQLBasic/Visualization/SlotLabelPainter.mqh>

//--- global strategy instance
Trader     *g_trader      = NULL;
DataClient *g_data_client = NULL;

// 再試行用ヘルパークラス
class CPendingDraw : public CObject
{
public:
   datetime time;
   color    col;
   CPendingDraw(datetime t, color c) : time(t), col(c) {}
};

/**
 * NestedCombinedActor
 * カプセル化された CMAPulseFilteredSignal を利用するActor
 */
class NestedCombinedActor : public Actor
{
private:
   CMAPulseFilteredSignal *m_signal;
   
   CStatusPainter    *m_dots;
   CSlotLabelPainter *m_labels;
   string             m_row_names[1];
   CArrayObj          m_pending_draws;

public:
   NestedCombinedActor() : Actor("NestedCombinedActor", PERIOD_CURRENT) 
   {
      // 専用シグナルクラスをインスタンス化 (25, 5, 100)
      m_signal = new CMAPulseFilteredSignal(25, 5, 100);
      
      int sub_win = ChartWindowFind();
      m_dots = new CStatusPainter("Nested-", 1, sub_win);
      m_labels = new CSlotLabelPainter("Nested-L-", 1, sub_win);
      
      m_row_names[0] = "Nested: (MA25/5 Pulse) @ MA100";
      m_labels.SetLabels(m_row_names);
      m_pending_draws.FreeMode(true);
   }

   virtual ~NestedCombinedActor()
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
      request_bars(bt, 300);
   }

   virtual void on_historical_data(const Bar &bar, string sender_id = "") override { _draw_status(bar); }
   virtual void on_bar(const Bar &bar) override { _draw_status(bar); _retry_pending(); }
   virtual void on_tick(const MqlTick &tick) override { _retry_pending(); m_labels.UpdateLayout(); }

private:
   void _draw_status(const Bar &bar)
   {
      if(!m_signal.initialized()) return;
      int sig_val = (int)m_signal.value();
      if(sig_val == 0) return;

      color col = (sig_val == 1) ? clrLime : clrRed;
      datetime time_sec = (datetime)(bar.ts_event / 1000000000LL);
      
      if(iBarShift(_Symbol, _Period, time_sec, false) == -1)
         m_pending_draws.Add(new CPendingDraw(time_sec, col));
      else
         m_dots.Draw(0, time_sec, col);
   }

   void _retry_pending()
   {
      if(m_pending_draws.Total() == 0) return;
      for(int i = m_pending_draws.Total() - 1; i >= 0; i--)
      {
         CPendingDraw *pd = (CPendingDraw*)m_pending_draws.At(i);
         if(iBarShift(_Symbol, _Period, pd.time, false) != -1)
         {
            m_dots.Draw(0, pd.time, pd.col);
            m_pending_draws.Delete(i);
         }
      }
   }
};

int OnInit()
{
   IndicatorSetDouble(INDICATOR_MINIMUM, 0.0);
   IndicatorSetDouble(INDICATOR_MAXIMUM, 1.0);
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   g_trader.add_actor(new NestedCombinedActor());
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
