//+------------------------------------------------------------------+
//|                                     TestRCIRealtime_Direct.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.03"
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

//--- Includes (Trader/Actor related excluded as requested)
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
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   Print(">>> RCI Direct Injection START <<<");

   // Set Buffers
   SetIndexBuffer(0, RCIBuffer,      INDICATOR_DATA);
   SetIndexBuffer(1, ColorBuffer,    INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2, DotBuffer,      INDICATOR_DATA);
   SetIndexBuffer(3, DotColorBuffer, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(4, LiveBuffer,     INDICATOR_DATA);

   // Matrix set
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

   // 1. Create Indicator Instance directly
   g_rci = new CRCIRealtime(PERIOD_VAL);
   
   // 2. Prepare BarType metadata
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

   int start = prev_calculated;
   if(start == 0)
   {
      g_rci.reset();
   }
   else
   {
      // To ensure continuity in Nautilus indicators which may have internal state,
      // we usually start slightly back or reset if necessary.
      // For RCIRealtime, if it handles single bar updates, start = prev_calculated - 1 is enough.
      start = prev_calculated - 1;
   }

   for(int i = start; i < rates_total; i++)
   {
      // 1. Construct Bar Object (Direct Injection)
      Bar bar;
      bar.bar_type = g_bt;
      bar.open     = open[i];
      bar.high     = high[i];
      bar.low      = low[i];
      bar.close    = close[i];
      bar.volume   = (double)tick_volume[i];
      bar.ts_event = (long)time[i] * 1000000000LL;
      bar.ts_init  = bar.ts_event;

      // 2. Inject into Indicator logic directly
      g_rci.handle_bar(bar);

      // 3. Fill Buffers (Confirmed Bars)
      if(i < rates_total - 1)
      {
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
         // 4. Handle Current (Live) Bar as Tick
         // In Direct Injection, the last index is always "live"
         LiveBuffer[i] = g_rci.live_value();
         
         // Clear confirmed data for the current bar to avoid overlap
         RCIBuffer[i]      = EMPTY_VALUE;
         ColorBuffer[i]    = EMPTY_VALUE;
         DotBuffer[i]      = EMPTY_VALUE;
         DotColorBuffer[i] = EMPTY_VALUE;
      }
   }

   return(rates_total);
}
