//+------------------------------------------------------------------+
//|                               TestMTFSignalStatusIndicator.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property indicator_separate_window 
#property indicator_minimum 0
#property indicator_maximum 1
#property indicator_buffers 0
#property indicator_plots   0
#property indicator_height  60

#include <nautilus/core.mqh>
#include <nautilus/MTFSignal.mqh>
#include <nautilus/signals/MATrendSignal.mqh>
#include <MQLBasic/Visualization/StatusPainter.mqh>
#include <MQLBasic/Visualization/SlotLabelPainter.mqh>

input bool InpIncludeLatest = false; // Include Latest Bar

// --- Global Instances ---
CMTFSynchronizer   *g_sync    = NULL;
CCombinedMTFSignal *g_signal  = NULL;
CMATrendSignal     *g_ma_m5   = NULL;
CMATrendSignal     *g_ma_m15  = NULL;

CStatusPainter     *g_dots    = NULL;
CSlotLabelPainter  *g_labels  = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   // 1. Sync & Signal Initialization
   g_sync = new CMTFSynchronizer("MQLBasic\\CustomBarSync\\ProviderBar", InpIncludeLatest);
   g_signal = new CCombinedMTFSignal();
   
   g_ma_m5 = new CMATrendSignal(14);
   g_ma_m15 = new CMATrendSignal(14);
   
   // M5とM15のMAを登録
   g_signal.addSymmetrySignal(g_ma_m5, PERIOD_M5, 1);
   g_signal.addSymmetrySignal(g_ma_m15, PERIOD_M15, 1);
   
   // 2. Painters Initialization
   //int sub_win = (int)ChartGetInteger(0, CHART_WINDOWS_TOTAL) - 1;
   int sub_win = ChartWindowFind();
   g_dots = new CStatusPainter("MTFSignal-", 3, sub_win);
   g_labels = new CSlotLabelPainter("MTFSignal-L-", 3, sub_win);
   
   string row_names[3] = {"M5 MA Trend", "M15 MA Trend", "Combined MTF"};
   g_labels.SetLabels(row_names);
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_sync != NULL) { delete g_sync; g_sync = NULL; }
   if(g_signal != NULL) { delete g_signal; g_signal = NULL; }
   // g_ma_m5, g_ma_m15 は g_signal 内で管理・削除される
   
   if(g_dots != NULL) { delete g_dots; g_dots = NULL; }
   if(g_labels != NULL) { delete g_labels; g_labels = NULL; }
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
{
   if(rates_total < 1) return(0);

   if(!g_sync.UpdateAll()) return 0;
   
   int start = prev_calculated > 0 ? prev_calculated  : 0;
start=rates_total-100;
   for(int i = start; i < rates_total; i++)
   {
      datetime bar_time = time[i];
      CMTFBarBundle* bundle = g_sync.SyncAtLevel(bar_time);
      
      if(bundle != NULL)
      {
         g_signal.handle_bar_mtf(bundle);
         
         if(g_signal.initialized())
         {
            // Slot 0: M5
            int sig_m5 = (int)g_ma_m5.value();
            color col_m5 = (sig_m5 == 1) ? clrLime : (sig_m5 == -1 ? clrRed : clrGray);
            g_dots.Draw(0, bar_time, col_m5);
            
            // Slot 1: M15
            int sig_m15 = (int)g_ma_m15.value();
            color col_m15 = (sig_m15 == 1) ? clrLime : (sig_m15 == -1 ? clrRed : clrGray);
            g_dots.Draw(1, bar_time, col_m15);
            
            // Slot 2: Combined
            int sig_comb = (int)g_signal.value();
            color col_comb = (sig_comb == 1) ? clrLime : (sig_comb == -1 ? clrRed : clrGray);
            g_dots.Draw(2, bar_time, col_comb);
         }
      }
   }
   
   // レイアウト更新（ウィンドウサイズ変更への対応）
   if(g_labels != NULL) g_labels.UpdateLayout();

   return(rates_total);
}

//+------------------------------------------------------------------+
