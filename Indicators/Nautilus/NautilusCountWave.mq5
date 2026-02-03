//+------------------------------------------------------------------+
//|                                         NautilusCountWave.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_separate_window
#property indicator_buffers 2
#property indicator_plots   2

//--- plot UpTrend
#property indicator_label1  "UpTrend"
#property indicator_type1   DRAW_HISTOGRAM
#property indicator_color1  clrDodgerBlue
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- plot DownTrend
#property indicator_label2  "DownTrend"
#property indicator_type2   DRAW_HISTOGRAM
#property indicator_color2  clrOrange
#property indicator_style2  STYLE_SOLID
#property indicator_width2  2

input int RCI_Short_Period = 9;
input int RCI_Long_Period = 26;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
// Use existing RCI implementation
#include <Nautilus/Indicators/OscZig/CRCIBarOnly.mqh>
#include <Nautilus/Indicators/OscWave/CCountWaveLogic.mqh>

// --- Global variables ---
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

double       UpTrendBuffer[];
double       DownTrendBuffer[];

// --- CountWave Actor ---
class CountWaveActor : public Actor
{
private:
   CRCIBarOnly     *m_rci_short;
   CRCIBarOnly     *m_rci_long;
   CCountWaveLogic *m_logic;
   bool             m_init_done;

public:
   CountWaveActor(int p_short, int p_long) 
      : Actor("CountWave"), m_init_done(false)
   {
      m_rci_short = new CRCIBarOnly(p_short);
      m_rci_long  = new CRCIBarOnly(p_long);
      m_logic     = new CCountWaveLogic();
   }
   
   ~CountWaveActor() 
   { 
      if(CheckPointer(m_rci_short) == POINTER_DYNAMIC) delete m_rci_short;
      if(CheckPointer(m_rci_long) == POINTER_DYNAMIC) delete m_rci_long;
      if(CheckPointer(m_logic) == POINTER_DYNAMIC) delete m_logic;
   }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      // We process manually in _update, so we don't necessarily need to register for auto-updates via register_indicator_for_bars
      // creating a BarType just for request
      BarType bt(_Symbol, _Period);
      request_bars(bt, 1000);
   }

   virtual void on_bar(const Bar &bar) override { _update(bar); }
    virtual void on_historical_data(const Bar &bar, string sender_id = "") override { _update(bar); }


private:
   void _update(const Bar &bar)
   {
      if (!m_init_done) {
         ArrayFill(UpTrendBuffer, 0, ArraySize(UpTrendBuffer), EMPTY_VALUE);
         ArrayFill(DownTrendBuffer, 0, ArraySize(DownTrendBuffer), EMPTY_VALUE);
         m_init_done = true;
      }

      // 1. Update RCI Components
      m_rci_short.handle_bar(bar);
      m_rci_long.handle_bar(bar);
      
      if (!m_rci_short.initialized() || !m_rci_long.initialized()) return;

      // 2. Update Logic
      double val_s = m_rci_short.value();
      double val_l = m_rci_long.value();
      int wave_count = m_logic.Update(val_s, val_l);
      
      // 3. Draw result
      // Logic uses Bar Close (finalized values), so we map to the bar that just closed (Open Time)
      datetime time_open = (datetime)(bar.ts_init / 1000000000LL);
      int idx = iBarShift(_Symbol, _Period, time_open, false);
      
      if (idx >= 0 && idx < ArraySize(UpTrendBuffer))
      {
         UpTrendBuffer[idx] = EMPTY_VALUE;
         DownTrendBuffer[idx] = EMPTY_VALUE;
         
         int abs_count = MathAbs(wave_count);
         bool is_even = (abs_count % 2 == 0);
         
         if (wave_count > 0) {
            // UpTrend Session (Blue)
            // Odd: Positive (Top), Even: Negative (Bottom)
            UpTrendBuffer[idx] = is_even ? -(double)abs_count : (double)abs_count;
         } else if (wave_count < 0) {
            // DownTrend Session (Orange)
            // Odd: Negative (Bottom), Even: Positive (Top)
            DownTrendBuffer[idx] = is_even ? (double)abs_count : -(double)abs_count;
         }
      }
   }
};

CountWaveActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, UpTrendBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, DownTrendBuffer, INDICATOR_DATA);
   
   ArraySetAsSeries(UpTrendBuffer, true);
   ArraySetAsSeries(DownTrendBuffer, true);
   
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(1, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   
   g_actor = new CountWaveActor(RCI_Short_Period, RCI_Long_Period); 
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
