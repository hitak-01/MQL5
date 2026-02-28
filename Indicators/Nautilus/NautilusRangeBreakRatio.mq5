//+------------------------------------------------------------------+
//|                                     NautilusRangeBreakRatio.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property description "Range Break Indicator (Ratio Based Squeeze)"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   0

double Dummy1[];
double Dummy2[];

//--- SQM & Range Parameters
input int    BB_Period        = 20;    // BB期間
input double BB_Multiplier    = 2.0;   // BB乗数
input int    KC_Period        = 20;    // KC期間
input double KC_Multiplier    = 1.5;   // KC乗数
input bool   KC_Use_ATR       = true;  // KC: ATR使用(false=High-Low)
input double SQZ_Threshold    = 1.0;   // Squeeze閾値 (BB幅/KC幅 <= これ)
input double BB_BREAK_M       = 1.5;   // ブレイク乗数 (BB幅 * BB_BREAK_M)
input double ZIG_MULT         = 0.5;   // ZigZag閾値 (BB幅 * ZIG_MULT)
input int    KC_ATR_Period    = 0;     // KC ATR期間(0=KC期間と同じ)
input int    KC_ATR_Shift     = 0;     // KC ATRシフト
input ENUM_MA_METHOD MA_Method      = MODE_SMA; // 平滑化方式 (SMA/EMA)
input int    Request_Bars     = 10000;

//--- UI Settings (Colors and Sizes)
input string Unique_ID     = "RATIO";   // Instance Unique ID
input color  RangeColor    = clrGray;   // Range Body Color
input color  BreakColorUp  = clrDeepSkyBlue; // Break Line Up
input color  BreakColorDn  = clrDeepPink;    // Break Line Down
input int    LineWidth     = 2;        // Line Width
input int    DotSize       = 3;        // ZigZag Point Size

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/Patterns/CRangeBreakRatio.mqh>

// Global variables
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

//+------------------------------------------------------------------+
//| Strategy Actor
//+------------------------------------------------------------------+
class RangeBreakRatioActor : public Actor
{
private:
   CRangeBreakRatio *m_logic;
   bool              m_init_done;
   string            m_prefix;
   
   int               m_prev_state;
   int               m_prev_count;

   // 描画済みオブジェクト管理用
   string            m_active_names[];

public:
   RangeBreakRatioActor() : Actor("RangeBreakRatioActor"), m_init_done(false), m_prev_state(-1), m_prev_count(0)
   {
      m_logic = new CRangeBreakRatio(BB_Period, BB_Multiplier, KC_Period, KC_Multiplier, KC_Use_ATR,
                                     BB_BREAK_M, ZIG_MULT, KC_ATR_Period, KC_ATR_Shift, MA_Method, SQZ_Threshold);
      m_prefix = "RBR_" + Unique_ID + "_";
      _clear_active_names();
   }

   ~RangeBreakRatioActor()
   {
      if (CheckPointer(m_logic) == POINTER_DYNAMIC) delete m_logic;
      ObjectsDeleteAll(0, m_prefix);
   }

   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_logic);
      request_bars(bt, Request_Bars);
   }

   virtual void on_bar(const Bar &bar) override                          { _update_ui(bar); }
   virtual void on_historical_data(const Bar &bar, string sid = "") override { _update_ui(bar); }

private:
   void _update_ui(const Bar &bar)
   {
      if (!m_logic.initialized()) return;

      int current_state = (int)m_logic.state();
      int current_count = m_logic.count();
      
      // 状態がリセットされた直後は描画をクリア
      if (current_state == STATE_SQUEEZE && m_prev_state != STATE_SQUEEZE) {
         ObjectsDeleteAll(0, m_prefix);
         _clear_active_names();
      }

      // --- 1. Range Box (Squeeze) ---
      if (current_state == STATE_SQUEEZE || current_state == STATE_WAIT || current_state == STATE_BREAK)
      {
         _draw_range_box(m_logic.squeeze_start(), bar.ts_init, m_logic.upper(), m_logic.lower());
      }

      // --- 2. Break Lines (WAIT or BREAK) ---
      if (current_state == STATE_WAIT || current_state == STATE_BREAK)
      {
         _draw_break_lines(m_logic.squeeze_start(), bar.ts_init, m_logic.break_up(), m_logic.break_dn());
      }

      // --- 3. ZigZag Points (BREAK only) ---
      if (current_state == STATE_BREAK && m_logic.zig_new_peak())
      {
         _draw_zigzag_point(m_logic.zig_peak_time(), m_logic.zig_peak_val(), m_logic.zig_peak_dir(), m_logic.count());
      }

      m_prev_state = current_state;
      m_prev_count = current_count;
   }

   void _draw_range_box(datetime start, long current_ns, double hi, double lo)
   {
      string name = m_prefix + "Box";
      datetime end = (datetime)(current_ns / 1000000000LL);
      if (ObjectFind(0, name) < 0) {
         ObjectCreate(0, name, OBJ_RECTANGLE, 0, start, hi, end, lo);
         ObjectSetInteger(0, name, OBJPROP_COLOR, RangeColor);
         ObjectSetInteger(0, name, OBJPROP_FILL, true);
         ObjectSetInteger(0, name, OBJPROP_BACK, true);
      } else {
         ObjectMove(0, name, 0, start, hi);
         ObjectMove(0, name, 1, end, lo);
      }
   }

   void _draw_break_lines(datetime start, long current_ns, double up, double dn)
   {
      datetime end = (datetime)(current_ns / 1000000000LL);
      string name_up = m_prefix + "LineUp";
      string name_dn = m_prefix + "LineDn";

      if (ObjectFind(0, name_up) < 0) {
         ObjectCreate(0, name_up, OBJ_TREND, 0, start, up, end, up);
         ObjectSetInteger(0, name_up, OBJPROP_COLOR, BreakColorUp);
         ObjectSetInteger(0, name_up, OBJPROP_WIDTH, LineWidth);
         ObjectSetInteger(0, name_up, OBJPROP_RAY_RIGHT, false);
      } else {
         ObjectMove(0, name_up, 1, end, up);
      }

      if (ObjectFind(0, name_dn) < 0) {
         ObjectCreate(0, name_dn, OBJ_TREND, 0, start, dn, end, dn);
         ObjectSetInteger(0, name_dn, OBJPROP_COLOR, BreakColorDn);
         ObjectSetInteger(0, name_dn, OBJPROP_WIDTH, LineWidth);
         ObjectSetInteger(0, name_dn, OBJPROP_RAY_RIGHT, false);
      } else {
         ObjectMove(0, name_dn, 1, end, dn);
      }
   }

   void _draw_zigzag_point(datetime time, double val, int dir, int count)
   {
      string name = m_prefix + "ZZ_" + IntegerToString(count);
      if (ObjectFind(0, name) < 0) {
         ObjectCreate(0, name, OBJ_ARROW, 0, time, val);
         ObjectSetInteger(0, name, OBJPROP_ARROWCODE, 159); // 円形ドット
         ObjectSetInteger(0, name, OBJPROP_COLOR, clrGold);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, DotSize);
      }
   }

   void _clear_active_names() { ArrayFree(m_active_names); }
};

RangeBreakRatioActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, Dummy1, INDICATOR_CALCULATIONS);
   SetIndexBuffer(1, Dummy2, INDICATOR_CALCULATIONS);
   
   g_trader      = new Trader();
   g_data_client = new DataClient();

   g_actor = new RangeBreakRatioActor();
   g_trader.add_actor(g_actor);

   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if (CheckPointer(g_trader)      != POINTER_INVALID) { delete g_trader;      g_trader      = NULL; }
   if (CheckPointer(g_data_client) != POINTER_INVALID) { delete g_data_client; g_data_client = NULL; }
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
   if (g_trader == NULL) return 0;
   static bool s_started = false;
   if (!s_started) { g_trader.start(); s_started = true; }
   g_trader.handle_tick();
   return rates_total;
}
