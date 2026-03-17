//+------------------------------------------------------------------+
//|                                    TestRCIRealtime_Unified.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.05"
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

//--- plot RCI (Direct Live)
#property indicator_label3  "RCI Live"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrYellow
#property indicator_style3  STYLE_DOT
#property indicator_width3  1

//--- Includes
#include <Nautilus/core.mqh>
#include <Nautilus/Indicators/RCIRealtime.mqh>

//--- Inputs
input int  PERIOD_VAL  = 14;

//--- Buffers
double RCIBuffer[];
double ColorBuffer[];
double DotBuffer[];
double DotColorBuffer[];
double LiveBuffer[];

//--- Global Objects
CRCIRealtime *g_rci = NULL;
BarType       g_bt;

//+------------------------------------------------------------------+
//| UNIFIED HELPERS (To be moved to DirectMapper.mqh later)        |
//+------------------------------------------------------------------+
// 1. 指定したインデックスのデータを抽出して Bar オブジェクトを構築・注入する
template<typename T>
void NautilusInject(T *indicator, int i, const BarType &bt,
                    const datetime &time[],
                    const double   &open[],
                    const double   &high[],
                    const double   &low[],
                    const double   &close[],
                    const long     &tick_volume[])
{
   Bar bar;
   bar.bar_type = bt;
   bar.open     = open[i];
   bar.high     = high[i];
   bar.low      = low[i];
   bar.close    = close[i];
   bar.volume   = (double)tick_volume[i];
   bar.ts_event = (long)time[i] * 1000000000LL;
   bar.ts_init  = bar.ts_event;

   // ポインタ演算なしで直接 handle_bar に流し込む
   indicator.handle_bar(bar);
}

// 2. 確定済みかどうかの判定ロジック
inline bool NautilusIsConfirmed(int i, int rates_total)
{
   return (i < rates_total - 1);
}

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   Print(">>> RCI Unified Injection START <<<");

   SetIndexBuffer(0, RCIBuffer,      INDICATOR_DATA);
   SetIndexBuffer(1, ColorBuffer,    INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2, DotBuffer,      INDICATOR_DATA);
   SetIndexBuffer(3, DotColorBuffer, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(4, LiveBuffer,     INDICATOR_DATA);

   ArraySetAsSeries(RCIBuffer,      false);
   ArraySetAsSeries(ColorBuffer,    false);
   ArraySetAsSeries(DotBuffer,      false);
   ArraySetAsSeries(DotColorBuffer, false);
   ArraySetAsSeries(LiveBuffer,     false);

   PlotIndexSetInteger(1, PLOT_ARROW, 159);

   IndicatorSetInteger(INDICATOR_LEVELS, 3);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 0,  80.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, -80.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 2,   0.0);

   g_rci = new CRCIRealtime(PERIOD_VAL);
   g_bt = BarType(_Symbol, _Period);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(CheckPointer(g_rci) == POINTER_DYNAMIC) delete g_rci;
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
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
   if(rates_total < PERIOD_VAL) return(0);

   int start = (prev_calculated > 0) ? prev_calculated - 1 : 0;
   if(start == 0) g_rci.reset();

   for(int i = start; i < rates_total; i++)
   {
      // A. 【共通】Injection
      NautilusInject(g_rci, i, g_bt, time, open, high, low, close, tick_volume);

      // B. 【個別】値の取得とバッファ更新
      if(NautilusIsConfirmed(i, rates_total))
      {
         // 確定足: value() を取得
         RCIBuffer[i]    = g_rci.value();
         ColorBuffer[i]  = g_rci.get_color_index();
         LiveBuffer[i]   = EMPTY_VALUE;

         if(g_rci.is_crossover_up())
         {
            DotBuffer[i]      = RCIBuffer[i];
            DotColorBuffer[i] = 1;
         }
         else if(g_rci.is_crossover_down())
         {
            DotBuffer[i]      = RCIBuffer[i];
            DotColorBuffer[i] = 0;
         }
         else
         {
            DotBuffer[i]      = EMPTY_VALUE;
            DotColorBuffer[i] = EMPTY_VALUE;
         }
      }
      else
      {
         // 現在足(Tick): live_value() を取得
         LiveBuffer[i] = g_rci.live_value();
         
         // 最新インデックスの過去データ用バッファはクリア
         RCIBuffer[i]      = EMPTY_VALUE;
         ColorBuffer[i]    = EMPTY_VALUE;
         DotBuffer[i]      = EMPTY_VALUE;
         DotColorBuffer[i] = EMPTY_VALUE;
      }
   }

   return(rates_total);
}
