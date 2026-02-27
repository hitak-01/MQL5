//+------------------------------------------------------------------+
//|                                           NautilusRCI_Impact.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.40"
#property indicator_separate_window
#property indicator_buffers 12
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

//--- plot Filtered ZigZag (Short) - Using DRAW_COLOR_SECTION
#property indicator_label7  "Short ZigZag (Filtered)"
#property indicator_type7   DRAW_COLOR_SECTION
#property indicator_color7  clrGold, clrNONE // 0: Gold, 1: Transparent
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
double       ZigZagColorBuffer[];
double       DotShortValidBuffer[];
double       DummyBuffer[];

input int    Request_Bars = 20000;

input int    LONG_PERIOD   = 52;
input int    SHORT_PERIOD  = 9;
input double SHORT_ZIG_T   = 15.0; 
input double LONG_ZIG_T    = 10.0; 
input double IMPACT_THRESHOLD = 50.0; 
input double FILTER_LEVEL    = 60.0;  
input double UPPER_LEVEL   = 85.0;
input double LOWER_LEVEL   = -85.0;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/Patterns/CRCIImpact.mqh>

Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

class RCIImpactActor : public Actor
{
private:
   CRCIImpact  *m_logic;
   bool         m_init_done;
   
   // ZigZag管理用
   int          m_last_dir;      
   int          m_last_idx;      
   bool         m_last_valid;    

public:
   RCIImpactActor(int lp, int sp, double szt, double lzt, double up, double low, double fl) 
      : Actor("RCIImpact"), m_init_done(false), m_last_dir(0), m_last_idx(-1), m_last_valid(false)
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
         ArrayFill(ZigZagColorBuffer, 0, ArraySize(ZigZagColorBuffer), 1.0); 
         ArrayFill(DotShortValidBuffer, 0, ArraySize(DotShortValidBuffer), EMPTY_VALUE);
         m_init_done = true;
      }

      if (!m_logic.initialized()) return;
 
      datetime time_sec = (datetime)(bar.ts_init / 1000000000LL);
      int idx = iBarShift(_Symbol, _Period, time_sec, false);
      if(idx < 0) return;

      if (idx < ArraySize(ImpactBuffer)) {
         LongRciBuffer[idx]  = m_logic.v_long();
         ShortRciBuffer[idx] = m_logic.v_short();
         
         if (m_logic.hit()) {
            ImpactBuffer[idx] = m_logic.impact();
            if (MathAbs(m_logic.impact()) >= IMPACT_THRESHOLD) {
               HighImpactBuffer[idx] = m_logic.v_long(); 
            }
         }
      }

      // Reversal Management
      ReversalEvent rs = m_logic.last_short_rev();
      if(rs.occurred) {
         int ridx = iBarShift(_Symbol, _Period, rs.time, false);
         if(ridx >= 0 && ridx < ArraySize(ZigZagShortBuffer)) {
            
            bool is_valid = m_logic.is_curr_rev_valid();
            
            // 交互性の維持: 同じ方向が続いた場合は古い点を消去
            if (m_last_dir != 0 && rs.new_direction == m_last_dir) {
               if (m_last_idx != -1 && m_last_idx != ridx) {
                  ZigZagShortBuffer[m_last_idx]   = EMPTY_VALUE;
                  ZigZagColorBuffer[m_last_idx]   = 1.0;
                  DotShortAllBuffer[m_last_idx]   = EMPTY_VALUE;
                  DotShortValidBuffer[m_last_idx] = EMPTY_VALUE;
               }
            }

            // 新しい点を記録
            ZigZagShortBuffer[ridx] = rs.value;
            DotShortAllBuffer[ridx] = rs.value;
            if (is_valid) DotShortValidBuffer[ridx] = rs.value;
            
            // 接続色: 今回と前回が共に有効、かつ方向が反転している場合のみ金色
            if (is_valid && m_last_valid && rs.new_direction != m_last_dir) {
               ZigZagColorBuffer[ridx] = 0.0; // Gold
            } else {
               ZigZagColorBuffer[ridx] = 1.0; // Transparent
            }

            // 状態保存
            m_last_dir   = rs.new_direction;
            m_last_idx   = ridx;
            m_last_valid = is_valid;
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
   SetIndexBuffer(7, ZigZagColorBuffer, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(8, DotShortValidBuffer, INDICATOR_DATA);
   SetIndexBuffer(9, DummyBuffer,    INDICATOR_CALCULATIONS);
   
   ArraySetAsSeries(LongRciBuffer,  true);
   ArraySetAsSeries(ShortRciBuffer, true);
   ArraySetAsSeries(ImpactBuffer,   true);
   ArraySetAsSeries(DotLongBuffer,  true);
   ArraySetAsSeries(DotShortAllBuffer, true);
   ArraySetAsSeries(HighImpactBuffer, true);
   ArraySetAsSeries(ZigZagShortBuffer, true);
   ArraySetAsSeries(ZigZagColorBuffer, true);
   ArraySetAsSeries(DotShortValidBuffer, true);
   
   PlotIndexSetInteger(3, PLOT_ARROW, 159);
   PlotIndexSetInteger(4, PLOT_ARROW, 159);
   PlotIndexSetInteger(5, PLOT_ARROW, 171); 
   PlotIndexSetInteger(7, PLOT_ARROW, 159); 
   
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
