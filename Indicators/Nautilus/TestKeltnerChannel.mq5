//+------------------------------------------------------------------+
//|                                           TestKeltnerChannel.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.02"
#property indicator_chart_window
#property indicator_buffers 3
#property indicator_plots   3

//--- plot Upper
#property indicator_label1  "KC Upper"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1

//--- plot Middle
#property indicator_label2  "KC Middle"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrGray
#property indicator_style2  STYLE_SOLID
#property indicator_width2  1

//--- plot Lower
#property indicator_label3  "KC Lower"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrDodgerBlue
#property indicator_style3  STYLE_SOLID
#property indicator_width3  1

//--- Inputs
input int            PERIOD_VAL     = 10;
input double         MULTIPLIER_VAL = 2.0;
input bool           USE_ATR_VAL    = true;
input ENUM_MA_METHOD MA_MODE_VAL    = MODE_SMA;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/KeltnerChannel.mqh>

// Global variables
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

double       UpperBuffer[];
double       MiddleBuffer[];
double       LowerBuffer[];

// --- Keltner Channel Strategy ---
class KeltnerChannelStrategy : public Actor
{
private:
   CKeltnerChannel *m_kc;

public:
   KeltnerChannelStrategy(int p, double m, ENUM_MA_METHOD mode, bool atr) : Actor("KeltnerChannelActor")
   {
      m_kc = new CKeltnerChannel(p, m, mode, atr);
   }
   
   ~KeltnerChannelStrategy() 
   { 
      if(CheckPointer(m_kc) == POINTER_DYNAMIC) delete m_kc; 
   }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_kc);
      
      request_bars(bt, 100);
   }

   virtual void on_tick(const MqlTick &tick) override { }
   virtual void on_bar(const Bar &bar) override { _draw_historical(bar); }
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override { _draw_historical(bar); }

private:
   void _draw_historical(const Bar &bar)
   {
      if (m_kc.initialized())
      {
         datetime time_sec = (datetime)(bar.ts_event / 1000000000LL);
         _draw_at_time(time_sec, m_kc.upper(), m_kc.middle(), m_kc.lower());
      }
   }

   void _draw_at_time(datetime time_sec, double u, double m, double l)
   {
      int idx = iBarShift(_Symbol, _Period, time_sec, false);
      int buf_size = ArraySize(MiddleBuffer);

      if(idx >= 0 && idx < buf_size)
      {
         UpperBuffer[idx]  = u;
         MiddleBuffer[idx] = m;
         LowerBuffer[idx]  = l;
      }
   }
};

KeltnerChannelStrategy *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, UpperBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, MiddleBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, LowerBuffer, INDICATOR_DATA);
   
   ArraySetAsSeries(UpperBuffer, true);
   ArraySetAsSeries(MiddleBuffer, true);
   ArraySetAsSeries(LowerBuffer, true);
   
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   
   g_actor = new KeltnerChannelStrategy(PERIOD_VAL, MULTIPLIER_VAL, MA_MODE_VAL, USE_ATR_VAL); 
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
   static bool s_started = false;
   if(!s_started) { g_trader.start(); s_started = true; }
   g_trader.handle_tick();
   return(rates_total);
}
