//+------------------------------------------------------------------+
//|                                           NautilusPivot_MQL.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 9
#property indicator_plots   5

//--- plot PP
#property indicator_label1  "PP"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrBlue
#property indicator_width1  1

//--- plot R1
#property indicator_label2  "R1"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOrange
#property indicator_width2  1

//--- plot R2
#property indicator_label3  "R2"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrRed
#property indicator_width2  1

//--- plot S1
#property indicator_label4  "S1"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrTeal
#property indicator_width4  1

//--- plot S2
#property indicator_label5  "S2"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrGreen
#property indicator_width5  1

//--- M Levels (Calculations only by default)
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

//+------------------------------------------------------------------+
//| Pivot Levels Structure                                           |
//+------------------------------------------------------------------+
struct PivotLevelsMQL
{
   double pp, r1, r2, s1, s2;
   double m1, m2, m3, m4;
};

//+------------------------------------------------------------------+
//| CPivotMQL Indicator Class                                        |
//| 任意TFのBarを受け取っても、前日の日足からPIVOTを計算する         |
//+------------------------------------------------------------------+
class CPivotMQL : public CIndicator
{
private:
   PivotLevelsMQL m_latest_levels;
   bool           m_initialized;
   string         m_symbol;

public:
   CPivotMQL(string symbol) : m_symbol(symbol), m_initialized(false) 
   {
      ZeroMemory(m_latest_levels);
   }

   virtual void reset() override { m_initialized = false; }

   virtual void handle_bar(const Bar &bar) override
   {
      datetime bar_time = (datetime)bar.ts_event;
      // このバーの日の開始時刻
      datetime day_start = bar_time - (bar_time % 86400);
      
      // 前日の日足を取得 (CopyRatesを使用)
      MqlRates rates[];
      if(CopyRates(m_symbol, PERIOD_D1, day_start - 1, 1, rates) == 1)
      {
         double h = rates[0].high;
         double l = rates[0].low;
         double c = rates[0].close;
         
         m_latest_levels.pp = (h + l + c) / 3.0;
         m_latest_levels.r1 = 2.0 * m_latest_levels.pp - l;
         m_latest_levels.s1 = 2.0 * m_latest_levels.pp - h;
         m_latest_levels.r2 = m_latest_levels.pp + (h - l);
         m_latest_levels.s2 = m_latest_levels.pp - (h - l);
         
         m_latest_levels.m1 = (m_latest_levels.s1 + m_latest_levels.s2) / 2.0;
         m_latest_levels.m2 = (m_latest_levels.s1 + m_latest_levels.pp) / 2.0;
         m_latest_levels.m3 = (m_latest_levels.r1 + m_latest_levels.pp) / 2.0;
         m_latest_levels.m4 = (m_latest_levels.r1 + m_latest_levels.r2) / 2.0;
         
         m_initialized = true;
      }
   }

   PivotLevelsMQL get_levels() const { return m_latest_levels; }
   virtual bool initialized() const override { return m_initialized; }
   virtual string name() const override { return "PivotMQL"; }
};

//+------------------------------------------------------------------+
//| Pivot Actor Class                                                |
//+------------------------------------------------------------------+
class PivotMQLActor : public Actor
{
private:
   CPivotMQL *m_indicator;

public:
   PivotMQLActor() : Actor("PivotMQLActor")
   {
      m_indicator = new CPivotMQL(_Symbol);
   }
   
   ~PivotMQLActor() { if(CheckPointer(m_indicator) == POINTER_DYNAMIC) delete m_indicator; }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      register_indicator_for_bars(BarType(_Symbol, _Period), m_indicator);
      
      // 最初にある程度のヒストリカルデータを要求
      request_bars(BarType(_Symbol, _Period), 10000);
   }

   virtual void on_bar(const Bar &bar) override { _draw(bar); }
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override { _draw(bar); }

private:
   void _draw(const Bar &bar)
   {
      if(!m_indicator.initialized()) return;
      
      datetime t = (datetime)bar.ts_event;
      int idx = iBarShift(_Symbol, _Period, t, false);
      if(idx < 0 || idx >= ArraySize(PPBuffer)) return;
      
      PivotLevelsMQL lv = m_indicator.get_levels();
      PPBuffer[idx] = lv.pp;
      R1Buffer[idx] = lv.r1;
      R2Buffer[idx] = lv.r2;
      S1Buffer[idx] = lv.s1;
      S2Buffer[idx] = lv.s2;
      M1Buffer[idx] = lv.m1;
      M2Buffer[idx] = lv.m2;
      M3Buffer[idx] = lv.m3;
      M4Buffer[idx] = lv.m4;
   }
};

//--- Global Variables
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;
PivotMQLActor *g_actor     = NULL;

double PPBuffer[], R1Buffer[], R2Buffer[], S1Buffer[], S2Buffer[];
double M1Buffer[], M2Buffer[], M3Buffer[], M4Buffer[];

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, PPBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, R1Buffer, INDICATOR_DATA);
   SetIndexBuffer(2, R2Buffer, INDICATOR_DATA);
   SetIndexBuffer(3, S1Buffer, INDICATOR_DATA);
   SetIndexBuffer(4, S2Buffer, INDICATOR_DATA);
   SetIndexBuffer(5, M1Buffer, INDICATOR_DATA);
   SetIndexBuffer(6, M2Buffer, INDICATOR_DATA);
   SetIndexBuffer(7, M3Buffer, INDICATOR_DATA);
   SetIndexBuffer(8, M4Buffer, INDICATOR_DATA);
   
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
      for(int i=5; i<=8; i++) 
      {
         PlotIndexSetInteger(i, PLOT_DRAW_TYPE, DRAW_LINE);
         PlotIndexSetInteger(i, PLOT_LINE_STYLE, STYLE_DASH);
         PlotIndexSetInteger(i, PLOT_LINE_COLOR, clrGold);
      }
   }

   g_trader = new Trader();
   g_data_client = new DataClient();
   g_actor = new PivotMQLActor();
   
   g_trader.add_actor(g_actor);
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| OnDeinit                                                         |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_trader != NULL) { delete g_trader; g_trader = NULL; }
   if(g_data_client != NULL) { delete g_data_client; g_data_client = NULL; }
   MessageBus::ReleaseInstance();
}

//+------------------------------------------------------------------+
//| OnCalculate                                                      |
//+------------------------------------------------------------------+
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
//+------------------------------------------------------------------+
