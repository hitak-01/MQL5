//+------------------------------------------------------------------+
//|                                         TestMATrend_Direct.mq5  |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property indicator_separate_window
#property indicator_buffers 0
#property indicator_plots   0

#include <nautilus/core.mqh>
#include <nautilus/signals/MATrendSignal.mqh>
#include <nautilus/utils/MQLToNautilus.mqh>
#include <MQLBasic/Visualization/StatusPainter.mqh>
#include <MQLBasic/Visualization/SlotLabelPainter.mqh>

input int MA_PERIOD = 14;

CMATrendSignal    *g_signal = NULL;
CStatusPainter    *g_dots   = NULL;
CSlotLabelPainter *g_labels = NULL;
BarType            g_bt;

//+------------------------------------------------------------------+
int OnInit()
{
   IndicatorSetDouble(INDICATOR_MINIMUM, 0.0);
   IndicatorSetDouble(INDICATOR_MAXIMUM, 1.0);

   int sub_win = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL) - 1;

   g_signal = new CMATrendSignal(MA_PERIOD);
   g_dots   = new CStatusPainter("MATrend-D-", 1, sub_win);
   g_labels = new CSlotLabelPainter("MATrend-DL-", 1, sub_win);
   g_bt     = BarType(_Symbol, _Period);

   string row_names[1];
   row_names[0] = StringFormat("MA(%d) Trend", MA_PERIOD);
   g_labels.SetLabels(row_names);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(CheckPointer(g_signal) == POINTER_DYNAMIC) delete g_signal;
   if(CheckPointer(g_dots)   == POINTER_DYNAMIC) delete g_dots;
   if(CheckPointer(g_labels) == POINTER_DYNAMIC) delete g_labels;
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
   if(rates_total < MA_PERIOD) return(0);

   int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
   if(start == 0) g_signal.reset();

   for(int i = start; i < rates_total; i++)
   {
      MQLRatesData mql = { time[i], open[i], high[i], low[i], close[i], tick_volume[i] };
      MQLToNautilusFeed(g_signal, i, rates_total, g_bt, mql);

      if(!g_signal.initialized()) continue;
      if(!NautilusIsConfirmed(i, rates_total)) continue;

      int    sig = (int)g_signal.value();
      color  col = (sig == 1) ? clrLime : (sig == -1 ? clrRed : clrGray);
      g_dots.Draw(0, time[i], col);
   }

   g_labels.UpdateLayout();
   return(rates_total);
}
