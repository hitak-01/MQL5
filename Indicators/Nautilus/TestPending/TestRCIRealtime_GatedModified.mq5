//+------------------------------------------------------------------+
//|                             TestRCIRealtime_GatedModified.mq5    |
//|                                                                  |
//| idx > 0 (同期完了) を確認するまで、Trader の start() 自体を止める     |
//| ことで、不整合なデータが handle_tick に流れるのを完全に防ぐ修正版。   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Test"
#property link      ""
#property version   "1.04"
#property indicator_separate_window
#property indicator_minimum -100
#property indicator_maximum 100
#property indicator_buffers 5
#property indicator_plots   3

//--- plot RCI (Confirmed)
#property indicator_label1  "RCI Confirmed"
#property indicator_type1   DRAW_COLOR_LINE
#property indicator_color1  clrAquamarine, clrPink
#property indicator_style1  STYLE_SOLID
#property indicator_width1  2

//--- plot Dots
#property indicator_label2  "RCI Dots"
#property indicator_type2   DRAW_COLOR_ARROW
#property indicator_color2  clrOrangeRed, clrDodgerBlue
#property indicator_style2  STYLE_SOLID
#property indicator_width2  3

//--- plot RCI (Realtime Live)
#property indicator_label3  "RCI Live"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrYellow
#property indicator_style3  STYLE_DOT
#property indicator_width3  1

//--- Inputs
input int  PERIOD_VAL  = 14;

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/RCIRealtime.mqh>

// Global variables
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

double       RCIBuffer[];
double       ColorBuffer[];
double       DotBuffer[];
double       DotColorBuffer[];
double       LiveBuffer[];

//+------------------------------------------------------------------+
//| RCI Strategy                                                      |
//+------------------------------------------------------------------+
class RCIRealtimeStrategy : public Actor
{
private:
   CRCIRealtime  *m_rci;
   bool           m_is_idx_negative;

public:
   RCIRealtimeStrategy(int p) : Actor("RCIRealtime")
   {
      m_rci = new CRCIRealtime(p);
      m_is_idx_negative = false;
   }

   ~RCIRealtimeStrategy()
   {
      if(CheckPointer(m_rci) == POINTER_DYNAMIC) delete m_rci;
   }

   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      subscribe_ticks(_Symbol);

      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_rci);
      register_indicator_for_ticks(_Symbol, m_rci);

      request_bars(bt, 100); 
      PrintFormat("[GatedModified] Strategy Started. PERIOD=%d", PERIOD_VAL);
   }

   virtual void on_tick(const MqlTick &tick) override
   {
      _draw_live();
   }

   virtual void on_bar(const Bar &bar) override
   {
      _draw_historical(bar);
   }

   virtual void on_historical_data(const Bar &bar, string sender_id = "") override
   {
      _draw_historical(bar);
   }

private:
   void _draw_historical(const Bar &bar)
   {
      datetime time_sec = (datetime)(bar.ts_event / 1000000000LL);
      if(m_rci.initialized())
      {
         _draw_at_time(time_sec, m_rci.value(), m_rci.get_color_index(),
                       m_rci.is_crossover_up(), m_rci.is_crossover_down());
      }
   }

   void _draw_at_time(datetime time_sec, double rci_val, int color_idx,
                      bool is_up, bool is_down)
   {
      int idx      = iBarShift(_Symbol, _Period, time_sec, false);
      int buf_size = ArraySize(RCIBuffer);

      if(idx >= 0 && idx < buf_size)
      {
         if(m_is_idx_negative)
         {
            PrintFormat("[Actor] Index Recovered! Drawing at idx %d (time=%s)", idx, TimeToString(time_sec));
            m_is_idx_negative = false;
         }

         RCIBuffer[idx]    = rci_val;
         ColorBuffer[idx]  = color_idx;
         LiveBuffer[idx]   = EMPTY_VALUE;

         if(is_up)
         {
            DotBuffer[idx]      = rci_val;
            DotColorBuffer[idx] = 1;
         }
         else if(is_down)
         {
            DotBuffer[idx]      = rci_val;
            DotColorBuffer[idx] = 0;
         }
         else
         {
            DotBuffer[idx]      = EMPTY_VALUE;
            DotColorBuffer[idx] = EMPTY_VALUE;
         }
      }
      else if(idx < 0)
      {
         m_is_idx_negative = true;
         // 正常な運用ならここを通らないはず
         PrintFormat("[CRITICAL] idx < 0 inside draw function! time=%s", TimeToString(time_sec));
      }
   }

   void _draw_live()
   {
      if(m_rci.initialized())
      {
         int buf_size = ArraySize(RCIBuffer);
         if(buf_size > 1)
         {
            LiveBuffer[0] = m_rci.live_value();
            LiveBuffer[1] = RCIBuffer[1]; 

            RCIBuffer[0]      = EMPTY_VALUE;
            ColorBuffer[0]    = EMPTY_VALUE;
            DotBuffer[0]      = EMPTY_VALUE;
            DotColorBuffer[0] = EMPTY_VALUE;
         }
      }
   }
};

RCIRealtimeStrategy *g_actor = NULL;

//+------------------------------------------------------------------+
int OnInit()
{
   PrintFormat(">>> RCI GatedModified [Strict Start Mode] <<<");

   SetIndexBuffer(0, RCIBuffer,      INDICATOR_DATA);
   SetIndexBuffer(1, ColorBuffer,    INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2, DotBuffer,      INDICATOR_DATA);
   SetIndexBuffer(3, DotColorBuffer, INDICATOR_COLOR_INDEX);
   SetIndexBuffer(4, LiveBuffer,     INDICATOR_DATA);

   ArraySetAsSeries(RCIBuffer,      true);
   ArraySetAsSeries(ColorBuffer,    true);
   ArraySetAsSeries(DotBuffer,      true);
   ArraySetAsSeries(DotColorBuffer, true);
   ArraySetAsSeries(LiveBuffer,     true);

   PlotIndexSetInteger(1, PLOT_ARROW, 159);

   IndicatorSetInteger(INDICATOR_LEVELS, 3);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 0,  80.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 1, -80.0);
   IndicatorSetDouble(INDICATOR_LEVELVALUE, 2,   0.0);

   g_trader      = new Trader();
   g_data_client = new DataClient();

   g_actor = new RCIRealtimeStrategy(PERIOD_VAL);
   g_trader.add_actor(g_actor);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_trader     != NULL) { delete g_trader;      g_trader      = NULL; }
   if(g_data_client != NULL) { delete g_data_client; g_data_client = NULL; }
   MessageBus::ReleaseInstance();
}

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
   if(g_trader == NULL) return 0;
   
   static bool s_started = false;

   // === 厳格なスタートゲート ===
   // インデックスが同期されるまで Trader を start させない。
   // これにより request_bars も、それに対するコールバックも一切発生させない。
   if(!s_started)
   {
      if(_CheckIndexGate())
      {
         Alert("[START GATE] Index synchronized. Starting Trader now!");
         g_trader.start(); 
         s_started = true;
      }
      else
      {
         // まだインデックスが不完全なら、何もせず抜ける
         return(rates_total);
      }
   }

   // 始動後、同期している時だけ handle_tick を実行
   if(_CheckIndexGate())
   {
      g_trader.handle_tick();
      ChartRedraw();
   }
   
   return(rates_total);
}

// ゲート：100本前のバーがチャート上に存在するか
bool _CheckIndexGate()
{
   int total_b = Bars(_Symbol, _Period);
   if(total_b < 105) return false;
   
   datetime t_check = iTime(_Symbol, _Period, 0);
   if(t_check <= 0) return false;
   
   int idx = iBarShift(_Symbol, _Period, t_check, false);
   
   // 100本前のバーのインデックスが正しく 100 (またはそれ以上) を返せばOK
   return (idx >= 0);
}
