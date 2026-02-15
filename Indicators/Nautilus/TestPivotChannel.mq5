//+------------------------------------------------------------------+
//|                                             TestPivotChannel.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.10"
#property indicator_chart_window
#property indicator_buffers 9
#property indicator_plots   5

//--- plot Levels
#property indicator_label1  "PP"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrBlue

#property indicator_label2  "R1"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOrange

#property indicator_label3  "R2"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrRed

#property indicator_label4  "S1"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrTeal

#property indicator_label5  "S2"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrGreen

#property indicator_label6  "M1"
#property indicator_type6   DRAW_NONE
#property indicator_label7  "M2"
#property indicator_type7   DRAW_NONE
#property indicator_label8  "M3"
#property indicator_type8   DRAW_NONE
#property indicator_label9  "M4"
#property indicator_type9   DRAW_NONE

input bool InpShowMLevels = false;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/indicators/PivotChannel.mqh>

Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

double PPBuffer[], R1Buffer[], R2Buffer[], S1Buffer[], S2Buffer[];
double M1Buffer[], M2Buffer[], M3Buffer[], M4Buffer[];

// --- Pivot Channel Actor ---
class PivotChannelStrategy : public Actor
{
private:
   CPivotChannel *m_pivot;
   BarType        m_daily_bt;

public:
   PivotChannelStrategy() : Actor("PivotChannelActor"), m_daily_bt(_Symbol, PERIOD_D1)
   {
      m_pivot = new CPivotChannel();
   }
   
   ~PivotChannelStrategy() 
   { 
      if(CheckPointer(m_pivot) == POINTER_DYNAMIC) delete m_pivot; 
   }
   
   virtual void on_start() override
   {
      // Subscribe to daily bars to calculate pivots
      subscribe_bars(m_daily_bt.symbol, (ENUM_TIMEFRAMES)m_daily_bt.timeframe);
      register_indicator_for_bars(m_daily_bt, m_pivot);
      
      // Subscribe to current timeframe for drawing
      subscribe_bars(_Symbol, _Period);
      
      // Request enough daily history to cover all visible intraday bars
      request_bars(m_daily_bt, 100);
      
      // Also request current timeframe history for backfill
      BarType current_bt(_Symbol, _Period);
      request_bars(current_bt, 5000);
   }

   virtual void on_bar(const Bar &bar) override
   {
      // When current timeframe bar arrives, draw it
      _draw_bar(bar);
   }

   virtual void on_historical_data(const Bar &bar, string sender_id = "") override
   {
      // Draw historical bars from current timeframe
      if(bar.bar_type.timeframe == _Period)
      {
         _draw_bar(bar);
      }
   }

private:
   void _draw_bar(const Bar &bar)
   {
      if(!m_pivot.initialized()) return;

      datetime bar_time = (datetime)(bar.ts_event / 1000000000LL);
      PivotLevels levels;
      
      if(m_pivot.get_levels_for_time(bar_time, levels))
      {
         int idx = iBarShift(_Symbol, _Period, bar_time, false);
         int buf_size = ArraySize(PPBuffer);
         
         if(idx >= 0 && idx < buf_size)
         {
            PPBuffer[idx] = levels.pp;
            R1Buffer[idx] = levels.r1;
            R2Buffer[idx] = levels.r2;
            S1Buffer[idx] = levels.s1;
            S2Buffer[idx] = levels.s2;
            
            if(InpShowMLevels)
            {
               M1Buffer[idx] = levels.m1;
               M2Buffer[idx] = levels.m2;
               M3Buffer[idx] = levels.m3;
               M4Buffer[idx] = levels.m4;
            }
         }
      }
   }
};

PivotChannelStrategy *g_actor = NULL;

int OnInit()
{
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   IndicatorSetString(INDICATOR_SHORTNAME, "Pivot Daily Channels");

   SetIndexBuffer(0, PPBuffer);
   SetIndexBuffer(1, R1Buffer);
   SetIndexBuffer(2, R2Buffer);
   SetIndexBuffer(3, S1Buffer);
   SetIndexBuffer(4, S2Buffer);
   SetIndexBuffer(5, M1Buffer);
   SetIndexBuffer(6, M2Buffer);
   SetIndexBuffer(7, M3Buffer);
   SetIndexBuffer(8, M4Buffer);
   
   ArraySetAsSeries(PPBuffer, true);
   ArraySetAsSeries(R1Buffer, true);
   ArraySetAsSeries(R2Buffer, true);
   ArraySetAsSeries(S1Buffer, true);
   ArraySetAsSeries(S2Buffer, true);
   ArraySetAsSeries(M1Buffer, true);
   ArraySetAsSeries(M2Buffer, true);
   ArraySetAsSeries(M3Buffer, true);
   ArraySetAsSeries(M4Buffer, true);

   if(InpShowMLevels)
   {
      PlotIndexSetInteger(5, PLOT_DRAW_TYPE, DRAW_LINE);
      PlotIndexSetInteger(6, PLOT_DRAW_TYPE, DRAW_LINE);
      PlotIndexSetInteger(7, PLOT_DRAW_TYPE, DRAW_LINE);
      PlotIndexSetInteger(8, PLOT_DRAW_TYPE, DRAW_LINE);
      PlotIndexSetInteger(5, PLOT_LINE_STYLE, STYLE_DASH);
      PlotIndexSetInteger(6, PLOT_LINE_STYLE, STYLE_DASH);
      PlotIndexSetInteger(7, PLOT_LINE_STYLE, STYLE_DASH);
      PlotIndexSetInteger(8, PLOT_LINE_STYLE, STYLE_DASH);
      PlotIndexSetInteger(5, PLOT_LINE_COLOR, clrGold);
      PlotIndexSetInteger(6, PLOT_LINE_COLOR, clrGold);
      PlotIndexSetInteger(7, PLOT_LINE_COLOR, clrGold);
      PlotIndexSetInteger(8, PLOT_LINE_COLOR, clrGold);
   }

   g_trader = new Trader();
   g_data_client = new DataClient(); 
   g_actor = new PivotChannelStrategy(); 
   g_trader.add_actor(g_actor); 

   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   if(CheckPointer(g_trader) != POINTER_INVALID) delete g_trader;
   if(CheckPointer(g_data_client) != POINTER_INVALID) delete g_data_client;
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
   static bool s_started = false;
   if(!s_started) { g_trader.start(); s_started = true; }
   g_trader.handle_tick();
   return(rates_total);
}
