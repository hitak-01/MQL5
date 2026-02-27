//+------------------------------------------------------------------+
//|                                           NautilusRCI_Impact.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.10"
#property indicator_separate_window
#property indicator_buffers 11
#property indicator_plots   8

//--- plot RCI Lines
#property indicator_label1  "Long RCI"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrSlateBlue
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1

#property indicator_label2  "Short RCI"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrSkyBlue
#property indicator_style2  STYLE_SOLID
#property indicator_width2  1

//--- plot Impact (Histogram)
#property indicator_label3  "Impact"
#property indicator_type3   DRAW_HISTOGRAM
#property indicator_color3  clrGold
#property indicator_style3  STYLE_SOLID
#property indicator_width3  2

//--- plot Reversal Dots (Long)
#property indicator_label4  "Dot Long"
#property indicator_type4   DRAW_ARROW
#property indicator_color4  clrSlateBlue
#property indicator_width4  2

//--- plot All Reversal Dots (Short)
#property indicator_label5  "Dot Short All"
#property indicator_type5   DRAW_ARROW
#property indicator_color5  clrSkyBlue
#property indicator_width5  1

//--- plot High Impact Symbol
#property indicator_label6  "High Impact"
#property indicator_type6   DRAW_ARROW
#property indicator_color6  clrRed
#property indicator_width6  3

//--- plot Filtered ZigZag (Short)
#property indicator_label7  "Short ZigZag (Filtered)"
#property indicator_type7   DRAW_SECTION
#property indicator_color7  clrGold
#property indicator_style7  STYLE_DOT
#property indicator_width7  1

//--- plot Valid Reversal Dots (Short)
#property indicator_label8  "Dot Short Valid"
#property indicator_type8   DRAW_ARROW
#property indicator_color8  clrGold
#property indicator_width8  3

//--- Internal Buffers
double       LongRciBuffer[];
double       ShortRciBuffer[];
double       ImpactBuffer[];
double       DotLongBuffer[];
double       DotShortAllBuffer[];
double       HighImpactBuffer[];
double       ZigZagShortBuffer[];
double       DotShortValidBuffer[];
double       DummyBuffer[];

input int    Request_Bars = 20000;

input int    LONG_PERIOD   = 52;
input int    SHORT_PERIOD  = 9;
input double SHORT_ZIG_T   = 15.0; 
input double LONG_ZIG_T    = 10.0; 
input double IMPACT_THRESHOLD = 100.0; 
input double FILTER_LEVEL    = 60.0;  
input double UPPER_LEVEL   = 85.0;
input double LOWER_LEVEL   = -85.0;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/Patterns/CRCIImpact.mqh>

// --- Global variables ---
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

// --- RCI Impact Actor ---
class RCIImpactActor : public Actor
{
private:
   CRCIImpact  *m_logic;
   bool         m_init_done;

public:
   RCIImpactActor(int lp, int sp, double szt, double lzt, double up, double low, double fl) 
      : Actor("RCIImpact"), m_init_done(false)
   {
      m_logic = new CRCIImpact(lp, sp, szt, lzt, up, low, fl);
   }
   
   ~RCIImpactActor() { if(CheckPointer(m_logic) == POINTER_DYNAMIC) delete m_logic; }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_logic);
      request_bars(bt, Request_Bars);
   }

   virtual void on_bar(const Bar &bar) override { _update(bar); }
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override { _update(bar); }

private:
   void _update(const Bar &bar)
   {
      if (!m_init_done) {
         ArrayFill(LongRciBuffer, 0, ArraySize(LongRciBuffer), EMPTY_VALUE);
         ArrayFill(ShortRciBuffer, 0, ArraySize(ShortRciBuffer), EMPTY_VALUE);
         ArrayFill(ImpactBuffer, 0, ArraySize(ImpactBuffer), 0.0);
         ArrayFill(DotLongBuffer, 0, ArraySize(DotLongBuffer), EMPTY_VALUE);
         ArrayFill(DotShortAllBuffer, 0, ArraySize(DotShortAllBuffer), EMPTY_VALUE);
         ArrayFill(HighImpactBuffer, 0, ArraySize(HighImpactBuffer), EMPTY_VALUE);
         ArrayFill(ZigZagShortBuffer, 0, ArraySize(ZigZagShortBuffer), EMPTY_VALUE);
         ArrayFill(DotShortValidBuffer, 0, ArraySize(DotShortValidBuffer), EMPTY_VALUE);
         m_init_done = true;
      }

      if (!m_logic.initialized()) return;
 
      datetime time_sec = (datetime)(bar.ts_init / 1000000000LL);
      int idx = iBarShift(_Symbol, _Period, time_sec, false);
      if(idx < 0) return;

      if (idx < ArraySize(ImpactBuffer)) {
         // RCI Lines
         LongRciBuffer[idx]  = m_logic.v_long();
         ShortRciBuffer[idx] = m_logic.v_short();
         
         // Impact Histogram
         ImpactBuffer[idx] = m_logic.impact();
         
         // High Impact Symbol
         if (m_logic.hit() && MathAbs(m_logic.impact()) >= IMPACT_THRESHOLD) {
            HighImpactBuffer[idx] = m_logic.v_long(); 
         }
      }

      // 1. Long Reversal Dots
      ReversalEvent rl = m_logic.long_rev();
      if(rl.occurred) {
         int ridx = iBarShift(_Symbol, _Period, rl.time, false);
         if(ridx >= 0 && ridx < ArraySize(DotLongBuffer)) DotLongBuffer[ridx] = rl.value;
      }
      
      // 2. Short Reversal Dots (All)
      ReversalEvent rs_all = m_logic.short_rev_all();
      if(rs_all.occurred) {
         int ridx = iBarShift(_Symbol, _Period, rs_all.time, false);
         if(ridx >= 0 && ridx < ArraySize(DotShortAllBuffer)) DotShortAllBuffer[ridx] = rs_all.value;
      }

      // 3. Short Reversal Dots (Valid / Filtered) & ZigZag
      ReversalEvent rs_valid = m_logic.short_rev_valid();
      if(rs_valid.occurred) {
         int ridx = iBarShift(_Symbol, _Period, rs_valid.time, false);
         if(ridx >= 0 && ridx < ArraySize(DotShortValidBuffer)) {
            DotShortValidBuffer[ridx] = rs_valid.value;
            ZigZagShortBuffer[ridx] = rs_valid.value;
         }
      }
   }
};

RCIImpactActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, LongRciBuffer,  INDICATOR_DATA);
   SetIndexBuffer(1, ShortRciBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, ImpactBuffer,   INDICATOR_DATA);
   SetIndexBuffer(3, DotLongBuffer,  INDICATOR_DATA);
   SetIndexBuffer(4, DotShortAllBuffer, INDICATOR_DATA);
   SetIndexBuffer(5, HighImpactBuffer, INDICATOR_DATA);
   SetIndexBuffer(6, ZigZagShortBuffer, INDICATOR_DATA);
   SetIndexBuffer(7, DotShortValidBuffer, INDICATOR_DATA);
   SetIndexBuffer(8, DummyBuffer,    INDICATOR_CALCULATIONS);
   
   ArraySetAsSeries(LongRciBuffer,  true);
   ArraySetAsSeries(ShortRciBuffer, true);
   ArraySetAsSeries(ImpactBuffer,   true);
   ArraySetAsSeries(DotLongBuffer,  true);
   ArraySetAsSeries(DotShortAllBuffer, true);
   ArraySetAsSeries(HighImpactBuffer, true);
   ArraySetAsSeries(ZigZagShortBuffer, true);
   ArraySetAsSeries(DotShortValidBuffer, true);
   
   // Arrow Settings (Dots)
   PlotIndexSetInteger(3, PLOT_ARROW, 159);
   PlotIndexSetInteger(4, PLOT_ARROW, 159);
   // Arrow Settings (High Impact Symbol) - Star or something distinct
   PlotIndexSetInteger(5, PLOT_ARROW, 171); // Star symbol
   PlotIndexSetInteger(7, PLOT_ARROW, 159); // Gold Dot
   
   PlotIndexSetDouble(3, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(4, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(5, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(6, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(7, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   
   g_actor = new RCIImpactActor(LONG_PERIOD, SHORT_PERIOD, SHORT_ZIG_T, LONG_ZIG_T, UPPER_LEVEL, LOWER_LEVEL, FILTER_LEVEL); 
   g_trader.add_actor(g_actor); 
   
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(g_trader != NULL) { delete g_trader; g_trader = NULL; }
   if(g_data_client != NULL) { delete g_data_client; g_data_client = NULL; }
   MessageBus::ReleaseInstance();
}

int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(g_trader == NULL) return 0;
   static bool started = false;
   if(!started) { g_trader.start(); started = true; }
   g_trader.handle_tick();
   return(rates_total);
}
