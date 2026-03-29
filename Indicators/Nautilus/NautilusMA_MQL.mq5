//+------------------------------------------------------------------+
//|                                              NautilusMA_MQL.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.06"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   1

//--- plot MA
#property indicator_label1  "Colored MTF MA"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrDodgerBlue, clrRed
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/MA.mqh>

//--- input parameters
input int                MA_Period = 21;             // MA期間（基準TF上での期間）
input ENUM_MA_METHOD     MA_Method = MODE_SMA;       // MA種類
input ENUM_TIMEFRAMES    MA_TF     = PERIOD_H1;      // 基準とするTimeframe

//+------------------------------------------------------------------+
//| CColoredMTFMA Indicator Class                                    |
//| IncludeのCMAをラップし、分単位スケールで計算する                |
//+------------------------------------------------------------------+
class CColoredMTFMA : public CIndicator
{
private:
   CMA      *m_ma;
   int       m_color_idx;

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
   CColoredMTFMA(ENUM_TIMEFRAMES target_tf, int base_period, ENUM_MA_TYPE type) : m_color_idx(0)
   {
      ENUM_TIMEFRAMES real_target = (target_tf == PERIOD_CURRENT) ? _Period : target_tf;
      int current_min = TFtoMinutes(_Period);
      int target_min  = TFtoMinutes(real_target);

      double k = (double)target_min / (double)current_min;
      int actual_period = (int)MathRound(base_period * k);
      if(actual_period < 2) actual_period = 2;

      m_ma = new CMA(type, actual_period);
      PrintFormat("CColoredMTFMA: Target=%s, Scale k=%.2f, ActualPeriod=%d", EnumToString(real_target), k, actual_period);
   }
   
   virtual ~CColoredMTFMA() { if(CheckPointer(m_ma) == POINTER_DYNAMIC) delete m_ma; }

   virtual void reset() override { m_ma.reset(); }

   virtual void handle_bar(const Bar &bar) override
   {
      double old_val = m_ma.value();
      m_ma.handle_bar(bar);
      _update_color(old_val);
   }

   virtual void handle_tick(const MqlTick &tick) override
   {
      double old_val = m_ma.value();
      m_ma.handle_tick(tick);
      _update_color(old_val);
   }

   void _update_color(double old_val)
   {
      if(m_ma.initialized())
      {
         double new_val = m_ma.value();
         if(new_val > old_val)      m_color_idx = 0; // blue
         else if(new_val < old_val) m_color_idx = 1; // red
      }
   }

   virtual bool   initialized() const override { return m_ma.initialized(); }
   virtual double value()       const override { return m_ma.value(); }
   int            color_index() const { return m_color_idx; }
   virtual string name()        const override { return "CColoredMTFMA"; }
};

//+------------------------------------------------------------------+
//| MA Actor Class                                                   |
//+------------------------------------------------------------------+
class MAColorActor : public Actor
{
private:
   CColoredMTFMA *m_ind;

public:
   MAColorActor() : Actor("MAColorActor")
   {
      ENUM_MA_TYPE type = (MA_Method == MODE_EMA) ? MA_EMA : MA_SMA;
      m_ind = new CColoredMTFMA(MA_TF, MA_Period, type);
   }
   
   ~MAColorActor() { if(CheckPointer(m_ind) == POINTER_DYNAMIC) delete m_ind; }
   
   // --- TestSMARealtime を参考にした初期設定 ---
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
         if(idx >= 0 && idx < ArraySize(MABuffer))
         {
            MABuffer[idx]    = m_ind.value();
            ColorBuffer[idx] = (double)m_ind.color_index();
            PrintFormat("[TSET] MA Confirmed at idx %d, Time %s, Val %.5f", idx, TimeToString(time_sec), m_ind.value());
         }
      }
   }

   void _draw_live()
   {
      if(m_ind.initialized())
      {
         MABuffer[0]    = m_ind.value();
         ColorBuffer[0] = (double)m_ind.color_index();
      }
   }
};

//--- Global Variables
Trader        *g_trader      = NULL;
DataClient    *g_data_client = NULL;
MAColorActor  *g_actor       = NULL;

double MABuffer[];
double ColorBuffer[];

//+------------------------------------------------------------------+
//| OnInit                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, MABuffer, INDICATOR_DATA);
   SetIndexBuffer(1, ColorBuffer, INDICATOR_COLOR_INDEX);
   
   ArraySetAsSeries(MABuffer, true);
   ArraySetAsSeries(ColorBuffer, true);
   ArrayInitialize(MABuffer, EMPTY_VALUE);

   g_trader = new Trader();
   g_data_client = new DataClient();
   g_actor = new MAColorActor();
   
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
