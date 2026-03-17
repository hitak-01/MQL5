//+------------------------------------------------------------------+
//|                                    TestRCIRealtime_Unified.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property indicator_separate_window
#property indicator_minimum -100
#property indicator_maximum 100
#property indicator_buffers 5
#property indicator_plots   3

//--- plot RCI (Confirmed)
#property indicator_label1  "RCI Confirmed"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrAquamarine, clrPink
#property indicator_width1  2

//--- plot Dots
#property indicator_label2  "RCI Dots"
#property indicator_type2   DRAW_COLOR_ARROW
#property indicator_color2  clrOrangeRed, clrDodgerBlue
#property indicator_style2  STYLE_SOLID
#property indicator_width2  3

//--- plot RCI (Live Segment)
#property indicator_label3  "RCI Live"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrYellow
#property indicator_style3  STYLE_DOT
#property indicator_width3  1

//--- Includes
#include <Nautilus/core.mqh>
#include <Nautilus/Indicators/RCIRealtime.mqh>
#include <nautilus/utils/MQLToNautilus.mqh> // Use the new generic utility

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
   Print(">>> RCI Unified (Using MQLToNautilus Utils) START <<<");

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
//| OnCalculate                                                      |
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
      // 1. Prepare Data Struct
      MQLRatesData mql = { time[i], open[i], high[i], low[i], close[i], tick_volume[i] };
      
      // 2. Feed into Indicator (Handled by global utility)
      MQLToNautilusFeed(g_rci, i, rates_total, g_bt, mql);

      // 3. Buffer Control (Specific to RCI)
      if(NautilusIsConfirmed(i, rates_total))
      {
         // --- Finalized History ---
         RCIBuffer[i]    = g_rci.value();
         ColorBuffer[i]  = g_rci.get_color_index();
         LiveBuffer[i]   = EMPTY_VALUE;

         if(g_rci.is_crossover_up()) { DotBuffer[i]=RCIBuffer[i]; DotColorBuffer[i]=1; }
         else if(g_rci.is_crossover_down()) { DotBuffer[i]=RCIBuffer[i]; DotColorBuffer[i]=0; }
         else { DotBuffer[i]=EMPTY_VALUE; DotColorBuffer[i]=EMPTY_VALUE; }
      }
      else
      {
         // --- Real-time Tick Segment ---
         RCIBuffer[i]      = EMPTY_VALUE; // Clear real-time index in finalized line
         ColorBuffer[i]    = EMPTY_VALUE;
         DotBuffer[i]      = EMPTY_VALUE;
         DotColorBuffer[i] = EMPTY_VALUE;

         LiveBuffer[i]     = g_rci.live_value();
         if(i > 0) LiveBuffer[i-1] = RCIBuffer[i-1]; // Link from the last finalized bar
      }
   }

   return(rates_total);
}

void OnDeinit(const int reason) { if(CheckPointer(g_rci) == POINTER_DYNAMIC) delete g_rci; }
