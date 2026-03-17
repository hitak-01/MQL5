//+------------------------------------------------------------------+
//|                               TestRCIRealtime_HandleBarGated.mq5 |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Test"
#property link      ""
#property version   "1.02"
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

      request_bars(bt, 100000); 
      PrintFormat("[HandleBarGated] Strategy Started. PERIOD=%d", PERIOD_VAL);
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
            Alert(StringFormat("[Actor] Recovered! idx %d found for %s", idx, TimeToString(time_sec)));
            m_is_idx_negative = false;
         }

         // --- 描画ロジック (PendingTestと完全一致) ---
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
         PrintFormat("[Actor] Skip Draw (idx < 0): %s", TimeToString(time_sec));
      }
   }

   void _draw_live()
   {
      if(m_rci.initialized())
      {
         LiveBuffer[0] = m_rci.live_value();
         LiveBuffer[1] = (ArraySize(RCIBuffer) > 1) ? RCIBuffer[1] : LiveBuffer[0];

         RCIBuffer[0]      = EMPTY_VALUE;
         ColorBuffer[0]    = EMPTY_VALUE;
         DotBuffer[0]      = EMPTY_VALUE;
         DotColorBuffer[0] = EMPTY_VALUE;
      }
   }
};

RCIRealtimeStrategy *g_actor = NULL;

//+------------------------------------------------------------------+
int OnInit()
{
   PrintFormat(">>> RCI HandleBarGated START <<<");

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
   if(!s_started) { g_trader.start(); s_started = true; }

   // ゲートチェックを行い、通れば一気に処理
   if(_CheckIndexGate())
   {
      static bool s_idx_was_negative = true;
      if(s_idx_was_negative)
      {
         Alert("[OnCalculate] Gate opened! Start processing.");
         s_idx_was_negative = false;
      }

      g_trader.handle_tick();
     // ChartRedraw();
   }
   
   return(rates_total);
}

// ゲートチェック共通関数
bool _CheckIndexGate()
{
   int total_b = Bars(_Symbol, _Period);
   if(total_b < 100) return false;
   
   datetime t_check = iTime(_Symbol, _Period, 100);
   if(t_check <= 0) return false;
   
   int idx = iBarShift(_Symbol, _Period, t_check, false);
   return (idx >= 0);
}
