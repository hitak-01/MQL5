//+------------------------------------------------------------------+
//|                                     NautilusRCI_ZigZagLimit.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_separate_window
#property indicator_buffers 3
#property indicator_plots   3

//--- plot RCI
#property indicator_label1  "RCI"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrCornflowerBlue
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- plot ZigZag (Limit Logic)
#property indicator_label2  "ZigZag"
#property indicator_type2   DRAW_SECTION
#property indicator_color2  clrRed
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2

//--- plot Dots
#property indicator_label3  "Dots"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  clrRed
#property indicator_width3  2

input int    Request_Bars = 20000;

input int    PERIOD_VAL = 27;
input double THRESHOLD = 60; // Reversal Threshold (outside zones)
input double UPPER_LEVEL = 85.0; // Force UP above this
input double LOWER_LEVEL = -85.0; // Force DOWN below this

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/OscZig/CRCILimitZigZag.mqh>

// --- Global variables ---
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

double       RciBuffer[];
double       ZigZagBuffer[];
double       DotBuffer[];

// --- RCI ZigZag Limit Actor ---
class RCIZigZagLimitActor : public Actor
{
private:
   CRCILimitZigZag  *m_logic;
   bool              m_init_done;

public:
   RCIZigZagLimitActor(int p, double thresh, double up, double low) 
      : Actor("RCIZigZagLimit"), m_init_done(false)
   {
      m_logic = new CRCILimitZigZag(p, thresh, up, low);
   }
   
   ~RCIZigZagLimitActor() { if(CheckPointer(m_logic) == POINTER_DYNAMIC) delete m_logic; }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_logic);
      request_bars(bt, Request_Bars);
   }

   virtual void on_bar(const Bar &bar) override { _update(bar); }

virtual void on_historical_data(const Bar &bar, string sender_id = "") override{_update(bar);}
private:
   void _update(const Bar &bar)
   {
      if (!m_init_done) {
         ArrayFill(RciBuffer, 0, ArraySize(RciBuffer), EMPTY_VALUE);
         ArrayFill(ZigZagBuffer, 0, ArraySize(ZigZagBuffer), EMPTY_VALUE);
         ArrayFill(DotBuffer, 0, ArraySize(DotBuffer), EMPTY_VALUE);
         m_init_done = true;
      }

      if (!m_logic.initialized()) return;
 
      // Use Open Time (ts_init) to identify the bar that just closed
      datetime time_sec = (datetime)(bar.ts_init / 1000000000LL);
      int idx = iBarShift(_Symbol, _Period, time_sec, false);
      if(idx < 0) return;

      // Map current finalized value to the bar that just closed (idx)
      if (idx < ArraySize(RciBuffer)) {
         RciBuffer[idx] = m_logic.value();
      }
      
      // Consume ZigZag state (confirmed peak)
      if (m_logic.new_peak_occurred()) {
         datetime peak_time = m_logic.last_peak_time();
         int peak_idx = iBarShift(_Symbol, _Period, peak_time, false);
         
         if (peak_idx >= 0 && peak_idx < ArraySize(ZigZagBuffer)) {
            ZigZagBuffer[peak_idx] = m_logic.last_peak_value();
         }
      }

      // Record Reversal Spot (Dot) at the moment direction changed
      ReversalEvent rev = m_logic.reversal_event();
      if (rev.occurred) {
         int rev_idx = iBarShift(_Symbol, _Period, rev.time, false);
         if (rev_idx >= 0 && rev_idx < ArraySize(DotBuffer)) {
            DotBuffer[rev_idx] = rev.value;
         }
      }
      
      // Update real-time "tip": Connect the last confirmed point (ZigZag tip) to current RCI
      if (ArraySize(ZigZagBuffer) > 1 && RciBuffer[1] != EMPTY_VALUE) {
         ZigZagBuffer[0] = EMPTY_VALUE;
         // If no existing peak at index 1, draw the developing line to RCI[1]
         if (ZigZagBuffer[1] == EMPTY_VALUE) {
            ZigZagBuffer[1] = RciBuffer[1];
         }
      }
   }
};

RCIZigZagLimitActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, RciBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, ZigZagBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, DotBuffer, INDICATOR_DATA);
   
   ArraySetAsSeries(RciBuffer, true);
   ArraySetAsSeries(ZigZagBuffer, true);
   ArraySetAsSeries(DotBuffer, true);
   
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(2, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   
   // Set Arrow Code for dots (e.g., 159 for circle, or 108 for dot)
   PlotIndexSetInteger(2, PLOT_ARROW, 159);
   
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   
   g_actor = new RCIZigZagLimitActor(PERIOD_VAL, THRESHOLD, UPPER_LEVEL, LOWER_LEVEL); 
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
