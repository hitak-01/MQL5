//+------------------------------------------------------------------+
//|                                     TestMTFSignalIndicator.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property indicator_separate_window 
#property indicator_buffers 2
#property indicator_plots   1

#property indicator_label1  "MTF Signal"
#property indicator_type1   DRAW_COLOR_ARROW
#property indicator_color1  clrLime, clrRed, clrGray
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#include <nautilus/core.mqh>
#include <nautilus/MTFSignal.mqh>
#include <nautilus/signals/MATrendSignal.mqh>

CMTFSynchronizer *g_sync  = NULL;

// Buffer arrays
double BufferVal[];
double BufferCol[];

//+------------------------------------------------------------------+
//| テスト用MTFシグナル: M5とM15の両方の移動平均トレンドを見る               |
//+------------------------------------------------------------------+
class CMyMTFTestSignal : public CMTFSignal {
private:
    CMATrendSignal* ma_m5;
    CMATrendSignal* ma_m15;

public:
    CMyMTFTestSignal() {
        ma_m5 = new CMATrendSignal(14);
        ma_m15 = new CMATrendSignal(14);
        
        // MTFSignal のベースクラスの関数でTFと紐づけて登録する
        add_dependency(ma_m5, PERIOD_M5);
        add_dependency(ma_m15, PERIOD_M15);
    }
    
    // サブクラスとしてのシグナル計算条件
    virtual bool isUpSignalMTF(CMTFBarBundle *bundle) override {
        if(!initialized()) return false;
        return (ma_m5.value() > ma_m15.value() );
    }

    virtual bool isDownSignalMTF(CMTFBarBundle *bundle) override {
        if(!initialized()) return false;
        return (ma_m5.value() < ma_m15.value() );
    }
};

CMyMTFTestSignal *g_signal = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
    g_sync = new CMTFSynchronizer("MQLBasic\\CustomBarSync\\ProviderBar");
    g_signal = new CMyMTFTestSignal();
    
    SetIndexBuffer(0, BufferVal, INDICATOR_DATA);
    SetIndexBuffer(1, BufferCol, INDICATOR_COLOR_INDEX);
    PlotIndexSetInteger(0, PLOT_ARROW, 159); // Dots

    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(g_sync != NULL) { delete g_sync; g_sync = NULL; }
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

    // MTFデータの同期
    bool all_ready = g_sync.UpdateAll();

    // 初回ロード完了判定
    if(prev_calculated == 0) {
        ArrayInitialize(BufferVal, EMPTY_VALUE);
        if(!all_ready) {
            return(0); // どれか一つでも計算未完了なら次回Tickへ
        }
    }
    
    int start = prev_calculated > 0 ? prev_calculated - 1 : 0;

    // Actorを使わずメインの時刻軸に合わせてルックアップと描画を行う
    for(int i = start; i < rates_total; i++) {
        datetime arbitrary_time = time[i]; 
        
        CMTFBarBundle* bundle = g_sync.SyncAtLevel(arbitrary_time);
        
        if(bundle != NULL) {
            g_signal.handle_bar_mtf(bundle);
            
            if(g_signal.initialized()) {
                int sig_val = (int)g_signal.value();
                // 0: Lime, 1: Red, 2: Gray
                int col_idx = (sig_val == 1) ? 0 : (sig_val == -1 ? 1 : 2);
                
                BufferVal[i] = 1.0; 
                BufferCol[i] = col_idx;
            } else {
                BufferVal[i] = EMPTY_VALUE;
            }
        } else {
            BufferVal[i] = EMPTY_VALUE;
        }
    }

    return(rates_total);
}
//+------------------------------------------------------------------+
