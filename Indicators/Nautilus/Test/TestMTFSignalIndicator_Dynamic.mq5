//+------------------------------------------------------------------+
//|                             TestMTFSignalIndicator_Dynamic.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property indicator_separate_window 
#property indicator_minimum 0
#property indicator_maximum 4
#property indicator_buffers 6
#property indicator_plots   3

#property indicator_label1  "M5 Signal"
#property indicator_type1   DRAW_COLOR_ARROW
#property indicator_color1  clrLime, clrRed, clrGray
#property indicator_width1  2

#property indicator_label2  "M15 Signal"
#property indicator_type2   DRAW_COLOR_ARROW
#property indicator_color2  clrLime, clrRed, clrGray
#property indicator_width2  2

#property indicator_label3  "Combined MTF Signal"
#property indicator_type3   DRAW_COLOR_ARROW
#property indicator_color3  clrLime, clrRed, clrGray
#property indicator_width3  2
//
#include <nautilus/core.mqh>
#include <nautilus/MTFSignal.mqh>
#include <nautilus/signals/MATrendSignal.mqh>

input bool InpIncludeLatest = false; // Include Latest Bar

CMTFSynchronizer *g_sync  = NULL;
CArrayObj g_bundle_history; // 動的生成したBundleを保持する配列

// Buffer arrays
double BufferM5Val[], BufferM5Col[];
double BufferM15Val[], BufferM15Col[];
double BufferCombVal[], BufferCombCol[];

CCombinedMTFSignal *g_signal = NULL;
CMATrendSignal *g_ma_m5 = NULL;
CMATrendSignal *g_ma_m15 = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
    g_sync = new CMTFSynchronizer("MQLBasic\\CustomBarSync\\ProviderBar", InpIncludeLatest);
    g_bundle_history.FreeMode(true); // deleteを自動で行う
    
    // シグナルの初期化
    g_signal = new CCombinedMTFSignal();
    g_ma_m5 = new CMATrendSignal(14);
    g_ma_m15 = new CMATrendSignal(14);
    
    g_signal.addSymmetrySignal(g_ma_m5, PERIOD_M5, 1);
    g_signal.addSymmetrySignal(g_ma_m15, PERIOD_M15, 1);
    
    SetIndexBuffer(0, BufferM5Val, INDICATOR_DATA);
    SetIndexBuffer(1, BufferM5Col, INDICATOR_COLOR_INDEX);
    SetIndexBuffer(2, BufferM15Val, INDICATOR_DATA);
    SetIndexBuffer(3, BufferM15Col, INDICATOR_COLOR_INDEX);
    SetIndexBuffer(4, BufferCombVal, INDICATOR_DATA);
    SetIndexBuffer(5, BufferCombCol, INDICATOR_COLOR_INDEX);
    
    for(int i=0; i<3; i++) {
        PlotIndexSetInteger(i, PLOT_ARROW, 159);
        PlotIndexSetDouble(i, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    }
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(g_sync != NULL) { delete g_sync; g_sync = NULL; }
    if(g_signal != NULL) { delete g_signal; g_signal = NULL; }
    g_bundle_history.Clear();
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
{
    if(rates_total < 1) return(0);
    if(!g_sync.UpdateAll()){return 0;}

    if(prev_calculated == 0) {
        ArrayInitialize(BufferM5Val, EMPTY_VALUE);
        ArrayInitialize(BufferM15Val, EMPTY_VALUE);
        ArrayInitialize(BufferCombVal, EMPTY_VALUE);
        g_bundle_history.Clear();
    }
    
    int start = prev_calculated > 0 ? prev_calculated - 1 : 0;
    if(start < 0) start = 0;

    for(int i = start; i < rates_total; i++) {
        datetime arbitrary_time = time[i]; 
        
        // 元の同期データ（使いまわしポインタ）を取得
        CMTFBarBundle* original = g_sync.SyncAtLevel(arbitrary_time);
        
        if(original != NULL) {
            // 【テスト：動的生成】
            // 毎回 new してインスタンスを独立させ、array に保持する
            CMTFBarBundle* dynamic_bundle = new CMTFBarBundle(arbitrary_time);
            dynamic_bundle.m1 = original.m1; dynamic_bundle.has_m1 = original.has_m1;
            dynamic_bundle.m5 = original.m5; dynamic_bundle.has_m5 = original.has_m5;
            dynamic_bundle.m15 = original.m15; dynamic_bundle.has_m15 = original.has_m15;
            dynamic_bundle.h1 = original.h1; dynamic_bundle.has_h1 = original.has_h1;
            dynamic_bundle.h4 = original.h4; dynamic_bundle.has_h4 = original.has_h4;
            
            g_bundle_history.Add(dynamic_bundle);
            
            // 生成した個別のインスタンスを使ってシグナル処理
            g_signal.handle_bar_mtf(dynamic_bundle);
            
            if(g_signal.initialized()) {
                int sig_m5 = (int)g_ma_m5.value();
                BufferM5Val[i] = 3.0;
                BufferM5Col[i] = (sig_m5 == 1) ? 0 : (sig_m5 == -1 ? 1 : 2);
                
                int sig_m15 = (int)g_ma_m15.value();
                BufferM15Val[i] = 2.0;
                BufferM15Col[i] = (sig_m15 == 1) ? 0 : (sig_m15 == -1 ? 1 : 2);
                
                int sig_comb = (int)g_signal.value();
                BufferCombVal[i] = 1.0;
                BufferCombCol[i] = (sig_comb == 1) ? 0 : (sig_comb == -1 ? 1 : 2);
            }
        }
    }

    return(rates_total);
}
