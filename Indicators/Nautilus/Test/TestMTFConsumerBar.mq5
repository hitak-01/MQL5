//+------------------------------------------------------------------+
//|                                           TestMTFConsumerBar.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property indicator_chart_window
#property indicator_buffers 5
#property indicator_plots   1

#property indicator_label1  "MTF Consumer Candles"
#property indicator_type1   DRAW_CANDLES
#property indicator_color1  clrAqua, clrAqua, clrMagenta
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#include <nautilus/MTFTypes.mqh>

input ENUM_TIMEFRAMES InpTF = PERIOD_H1;    // Test Timeframe
input bool InpIncludeLatest = false;        // Include Latest Bar

CMTFDataFetcher *g_fetcher = NULL;

double BufferO[];
double BufferH[];
double BufferL[];
double BufferC[];
double BufferTime[]; // internal buffer for time mapping

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
    g_fetcher = new CMTFDataFetcher(_Symbol, InpTF, "MQLBasic\\CustomBarSync\\ProviderBar", InpIncludeLatest);
    
    SetIndexBuffer(0, BufferO, INDICATOR_DATA);
    SetIndexBuffer(1, BufferH, INDICATOR_DATA);
    SetIndexBuffer(2, BufferL, INDICATOR_DATA);
    SetIndexBuffer(3, BufferC, INDICATOR_DATA);
    SetIndexBuffer(4, BufferTime, INDICATOR_CALCULATIONS); // hidden buffer
    
    ArraySetAsSeries(BufferO, false);
    ArraySetAsSeries(BufferH, false);
    ArraySetAsSeries(BufferL, false);
    ArraySetAsSeries(BufferC, false);
    ArraySetAsSeries(BufferTime, false);
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(g_fetcher != NULL) {
        delete g_fetcher;
        g_fetcher = NULL;
    }
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
{
    if(rates_total < 1) return(0);

    g_fetcher.Update();
    
    int start = prev_calculated > 0 ? prev_calculated - 1 : 0;
    
    // ConsumerBarの構造を参考に、最新の計算位置からループ
    for(int i = start; i < rates_total; i++) {
        // 対象とする時刻を、テスト対象タイムフレーム（InpTF）の開始時刻に揃える
        datetime target_time = time[i] - (time[i] % PeriodSeconds(InpTF));
        CBar* b = g_fetcher.GetBarByTime(target_time);
        
        if (b != NULL) {
            BufferO[i] = b.data.open;
            BufferH[i] = b.data.high;
            BufferL[i] = b.data.low;
            BufferC[i] = b.data.close;
        } else {
            BufferO[i] = EMPTY_VALUE;
            BufferH[i] = EMPTY_VALUE;
            BufferL[i] = EMPTY_VALUE;
            BufferC[i] = EMPTY_VALUE;
        }
    }

    return(rates_total);
}
//+------------------------------------------------------------------+
