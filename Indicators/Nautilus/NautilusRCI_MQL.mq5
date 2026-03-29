//+------------------------------------------------------------------+
//|                                             NautilusRCI_MQL.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_separate_window
#property indicator_minimum -100
#property indicator_maximum 100
#property indicator_buffers 2
#property indicator_plots   1

//--- plot RCI
#property indicator_label1  "MTF RCI"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrAquamarine, clrPink
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/RCIRealtime.mqh>

//--- input parameters
input int                RCI_Period = 14;            // RCI期間（基準TF上での期間）
input ENUM_TIMEFRAMES    RCI_TF     = PERIOD_CURRENT; // 基準とするTimeframe

//+------------------------------------------------------------------+
//| CColoredMTFRCI Indicator Class                                   |
//+------------------------------------------------------------------+
class CColoredMTFRCI : public CIndicator
{
private:
   CRCIRealtime *m_rci;
   
   int TFtoMinutes(ENUM_TIMEFRAMES tf)
   {
      switch(tf)
      {
         case PERIOD_M1:  return 1;
         case PERIOD_M2:  return 2;
         case PERIOD_M3:  return 3;
         case PERIOD_M4:  return 4;
         case PERIOD_M5:  return 5;
         case PERIOD_M6:  return 6;
         case PERIOD_M10: return 10;
         case PERIOD_M12: return 12;
         case PERIOD_M15: return 15;
         case PERIOD_M20: return 20;
         case PERIOD_M30: return 30;
         case PERIOD_H1:  return 60;
         case PERIOD_H2:  return 120;
         case PERIOD_H3:  return 180;
         case PERIOD_H4:  return 240;
         case PERIOD_H6:  return 360;
         case PERIOD_H8:  return 480;
         case PERIOD_H12: return 720;
         case PERIOD_D1:  return 1440;
         case PERIOD_W1:  return 10080;
         case PERIOD_MN1: return 43200;
         default:         return (int)(PeriodSeconds(tf) / 60);
      }
   }

public:
   CColoredMTFRCI(ENUM_TIMEFRAMES target_tf, int base_period)
   {
      ENUM_TIMEFRAMES real_target = (target_tf == PERIOD_CURRENT) ? _Period : target_tf;
      int current_min = TFtoMinutes(_Period);
      int target_min  = TFtoMinutes(real_target);

      double k = (double)target_min / (double)current_min;
      int actual_period = (int)MathRound(base_period * k);
      if(actual_period < 2) actual_period = 2;

      m_rci = new CRCIRealtime(actual_period);
      PrintFormat("CColoredMTFRCI: Target=%s, Scale k=%.2f, ActualPeriod=%d", EnumToString(real_target), k, actual_period);
   }
   
   virtual ~CColoredMTFRCI() { if(CheckPointer(m_rci) == POINTER_DYNAMIC) delete m_rci; }

   virtual void reset() override { m_rci.reset(); }

   virtual void handle_bar(const Bar &bar) override { m_rci.handle_bar(bar); }
   virtual void handle_tick(const MqlTick &tick) override { m_rci.handle_tick(tick); }

   virtual bool   initialized() const override { return m_rci.initialized(); }
   virtual double value()       const override { return m_rci.value(); }
   
   double         live_value()  const { return m_rci.live_value(); }
   int            color_index() const { return m_rci.get_color_index(); }
   virtual string name()        const override { return "CColoredMTFRCI"; }
};

//+------------------------------------------------------------------+
//| RCI Actor Class                                                  |
//+------------------------------------------------------------------+
class RCIColorActor : public Actor
{
private:
   CColoredMTFRCI *m_ind;

public:
   RCIColorActor() : Actor("RCIColorActor")
   {
      m_ind = new CColoredMTFRCI(RCI_TF, RCI_Period);
   }
   
   ~RCIColorActor() { if(CheckPointer(m_ind) == POINTER_DYNAMIC) delete m_ind; }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      subscribe_ticks(_Symbol);
      
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_ind);
      register_indicator_for_ticks(_Symbol, m_ind);
      
      request_bars(bt, 10000);
   }

   virtual void on_tick(const MqlTick &tick) override { _draw_live(); }
   virtual void on_bar(const Bar &bar) override { _draw_historical(bar); }
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override { _draw_historical(bar); }

private:
   void _draw_historical(const Bar &bar)
   {
      if(m_ind.initialized())
      {
         datetime time_sec = (datetime)bar.ts_event;
         int idx = iBarShift(_Symbol, _Period, time_sec, false);
         if(idx >= 0 && idx < ArraySize(RCIBuffer))
         {
            RCIBuffer[idx]    = m_ind.value();
            ColorBuffer[idx]  = (double)m_ind.color_index();
            PrintFormat("[TSET] RCI Confirmed at idx %d, Time %s, Val %.2f", idx, TimeToString(time_sec), m_ind.value());
         }
      }
   }

   void _draw_live()
   {
      if(m_ind.initialized())
      {
         RCIBuffer[0]    = m_ind.live_value();
         ColorBuffer[0]  = (double)m_ind.color_index();
      }
   }
};

//--- Global Variables
Trader        *g_trader      = NULL;
DataClient    *g_data_client = NULL;
RCIColorActor *g_actor       = NULL;

double RCIBuffer[];
double ColorBuffer[];

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, RCIBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, ColorBuffer, INDICATOR_COLOR_INDEX);
   
   ArraySetAsSeries(RCIBuffer, true);
   ArraySetAsSeries(ColorBuffer, true);
   ArrayInitialize(RCIBuffer, EMPTY_VALUE);

   IndicatorSetString(INDICATOR_SHORTNAME, "NautilusRCI_MQL");

   g_trader = new Trader();
   g_data_client = new DataClient();
   g_actor = new RCIColorActor();
   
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
