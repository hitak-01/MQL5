//+------------------------------------------------------------------+
//|                                     TestMTFSignalIndicator.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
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

#include <nautilus/core.mqh>
#include <nautilus/MTFSignal.mqh>
#include <nautilus/signals/MATrendSignal.mqh>

input bool InpIncludeLatest = false; // Include Latest Bar

//+------------------------------------------------------------------+
//| Bundleを自動で生成・履歴管理するクラス                           |
//+------------------------------------------------------------------+
class CMTFBundleProvider
{
private:
    CMTFSynchronizer* m_sync;
    CArrayObj         m_bundles;

public:
    CMTFBundleProvider(CMTFSynchronizer* sync) : m_sync(sync) {
        m_bundles.FreeMode(true);
    }
    
    // M1のバーに合わせてBundleを自動生成
    void Update() {
        int m1_total = m_sync.M1Total();
        int start = m_bundles.Total();
        
        for(int i = start; i < m1_total; i++) {
            CBar* b1 = m_sync.M1At(i);
            if(b1 == NULL) continue;
            
            datetime t = (datetime)b1.data.ts_event;
            CMTFBarBundle* src = m_sync.SyncAtLevel(t);
            if(src == NULL) continue;
            
            CMTFBarBundle* target = new CMTFBarBundle(t);
            CopyBundle(target, src);
            m_bundles.Add(target);
        }
    }
    
    // datetimeベースの二部探索
    CMTFBarBundle* GetBundle(datetime t) {
        int low = 0;
        int high = m_bundles.Total() - 1;
        
        while(low <= high) {
            int mid = (low + high) / 2;
            CMTFBarBundle* b = (CMTFBarBundle*)m_bundles.At(mid);
            if(b.time == t) return b;
            if(b.time < t) low = mid + 1;
            else high = mid - 1;
        }
        return NULL;
    }

private:
    void CopyBundle(CMTFBarBundle* dst, CMTFBarBundle* src) {
        dst.time = src.time;
        dst.m1 = src.m1;   dst.has_m1 = src.has_m1;
        dst.m5 = src.m5;   dst.has_m5 = src.has_m5;
        dst.m15 = src.m15; dst.has_m15 = src.has_m15;
        dst.h1 = src.h1;   dst.has_h1 = src.has_h1;
        dst.h4 = src.h4;   dst.has_h4 = src.has_h4;
    }
};

CMTFSynchronizer   *g_sync  = NULL;
CMTFBundleProvider *g_bp    = NULL;

// Buffer arrays
double BufferM5Val[], BufferM5Col[];
double BufferM15Val[], BufferM15Col[];
double BufferCombVal[], BufferCombCol[];

CCombinedMTFSignal *g_signal = NULL;
CMATrendSignal      *g_ma_m5  = NULL;
CMATrendSignal      *g_ma_m15 = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
    g_sync = new CMTFSynchronizer("MQLBasic\\CustomBarSync\\ProviderBar", InpIncludeLatest);
    g_bp = new CMTFBundleProvider(g_sync);
    
    // シグナルの初期化
    g_signal = new CCombinedMTFSignal();
    
    g_ma_m5 = new CMATrendSignal(14);
    g_ma_m15 = new CMATrendSignal(14);
    
    // M5とM15のMAが共に上向き(1)のときにUpSignalとする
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
    if(g_bp   != NULL) { delete g_bp;   g_bp   = NULL; }
    if(g_signal != NULL) { delete g_signal; g_signal = NULL; }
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
    
    // M1ベースでBundleを更新
    g_bp.Update();

    if(prev_calculated == 0) {
        ArrayInitialize(BufferM5Val, EMPTY_VALUE);
        ArrayInitialize(BufferM15Val, EMPTY_VALUE);
        ArrayInitialize(BufferCombVal, EMPTY_VALUE);
    }
    
    int start = prev_calculated > 0 ? prev_calculated - 1 : 0;
    if(start < 0) start = 0;

    for(int i = start; i < rates_total; i++) {
        // 時刻ベースでBundleを取得
        CMTFBarBundle* bundle = g_bp.GetBundle(time[i]);
        
        if(bundle != NULL) {
            g_signal.handle_bar_mtf(bundle);
            
            if(g_signal.initialized()) {
                // 1. M5 単体
                int sig_m5 = (int)g_ma_m5.value();
                BufferM5Val[i] = 3.0;
                BufferM5Col[i] = (sig_m5 == 1) ? 0 : (sig_m5 == -1 ? 1 : 2);
                
                // 2. M15 単体
                int sig_m15 = (int)g_ma_m15.value();
                BufferM15Val[i] = 2.0;
                BufferM15Col[i] = (sig_m15 == 1) ? 0 : (sig_m15 == -1 ? 1 : 2);
                
                // 3. Combined
                int sig_comb = (int)g_signal.value();
                BufferCombVal[i] = 1.0;
                BufferCombCol[i] = (sig_comb == 1) ? 0 : (sig_comb == -1 ? 1 : 2);
            }
        }
    }

    return(rates_total);
}
//+------------------------------------------------------------------+
