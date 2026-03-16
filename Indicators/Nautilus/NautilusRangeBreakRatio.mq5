#property indicator_separate_window
#property indicator_buffers 4
#property indicator_plots   2

//--- plot State
#property indicator_label1  "Range State"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrSlateBlue
#property indicator_width1  1

//--- plot Count
#property indicator_label2  "ZigZag Count"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrGold
#property indicator_width2  2

double StateBuffer[];
double CountBuffer[];
double Dummy1[];
double Dummy2[];

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/Patterns/CRangeBreakRatio.mqh>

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
input ENUM_BREAK_SOURCE Break_Source = BREAK_SOURCE_CLOSE; // ブレイク判定ソース
input int    Request_Bars     = 10000;

//--- UI Settings (Colors and Sizes)
input string Unique_ID     = "RATIO";   // Instance Unique ID
input color  Col_Range     = clrAqua;   // Range Line Color
input int    Wid_Range     = 1;         // Range Line Width
input color  Col_BreakLine = clrRed;    // Break Line Color
input int    Wid_BreakLine = 1;         // Break Line Width
input color  Col_ZigMain   = clrGold;   // Zig Point Color
input color  Col_ZigBreak  = clrRed;    // Break-side Zig Point Color
input int    Siz_Zig       = 12;        // Zig Point Size

// Global variables
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

class RangeBreakRatioActor : public Actor
{
private:
   CRangeBreakRatio *m_logic;
   bool              m_init_done;
   string            m_prefix;
   int               m_prev_state;
   int               m_prev_count;
   
   string            m_active_up_name;
   string            m_active_lo_name;
   string            m_active_bup_name;
   string            m_active_blo_name;

public:
   RangeBreakRatioActor() : Actor("RangeBreakRatioActor"), m_init_done(false), m_prev_state(-1), m_prev_count(0)
   {
      m_logic = new CRangeBreakRatio(BB_Period, BB_Multiplier, KC_Period, KC_Multiplier, KC_Use_ATR,
                                     BB_BREAK_M, ZIG_MULT, KC_ATR_Period, KC_ATR_Shift, MA_Method, SQZ_Threshold, Break_Source);
      m_prefix = "RBR_" + Unique_ID + "_";
      _clear_active_names();
   }

   ~RangeBreakRatioActor() { if (CheckPointer(m_logic) == POINTER_DYNAMIC) delete m_logic; }

   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_logic);
      request_bars(bt, Request_Bars);
   }

   virtual void on_bar(const Bar &bar) override { _update(bar); }
   virtual void on_historical_data(const Bar &bar, string sid = "") override { _update(bar); }

private:
   void _clear_active_names() {
      m_active_up_name = ""; m_active_lo_name = "";
      m_active_bup_name = ""; m_active_blo_name = "";
   }

   void _update(const Bar &bar)
   {
      if (!m_init_done) {
         ArrayFill(StateBuffer, 0, ArraySize(StateBuffer), EMPTY_VALUE);
         ArrayFill(CountBuffer, 0, ArraySize(CountBuffer), EMPTY_VALUE);
         m_init_done = true;
      }

      if (!m_logic.initialized()) return;

      datetime time_sec = (datetime)(bar.ts_init / 1000000000LL);
      int idx = iBarShift(_Symbol, _Period, time_sec, false);
      if(idx < 0) return;

      StateBuffer[idx] = (double)m_logic.state();
      CountBuffer[idx] = (m_logic.count() > 0) ? (double)m_logic.count() : EMPTY_VALUE;

      _handle_drawing(idx, time_sec, bar);
   }

   void _handle_drawing(int idx, datetime time, const Bar &bar)
   {
      ENUM_RANGE_STATE current_state = m_logic.state();
      int current_count = m_logic.count();

      // WAITに入った瞬間にライン描画開始
      if (current_state == STATE_WAIT && m_prev_state == STATE_SQUEEZE) {
         string ts = TimeToString(m_logic.squeeze_start(), TIME_DATE|TIME_MINUTES|TIME_SECONDS);
         m_active_up_name = m_prefix + "RangeUp_" + ts;
         m_active_lo_name = m_prefix + "RangeLo_" + ts;
         m_active_bup_name = m_prefix + "BreakUp_" + ts;
         m_active_blo_name = m_prefix + "BreakLo_" + ts;
         
         datetime t0 = m_logic.squeeze_start();
         _create_hline(m_active_up_name, t0, time, m_logic.upper(), Col_Range, STYLE_SOLID, Wid_Range);
         _create_hline(m_active_lo_name, t0, time, m_logic.lower(), Col_Range, STYLE_SOLID, Wid_Range);
         _create_hline(m_active_bup_name, t0, time, m_logic.break_up(), Col_BreakLine, STYLE_DOT, Wid_BreakLine);
         _create_hline(m_active_blo_name, t0, time, m_logic.break_dn(), Col_BreakLine, STYLE_DOT, Wid_BreakLine);
      }

      // 進行中は延長
      if (current_state == (int)STATE_WAIT) {
         _extend_hline(m_active_up_name, time, m_logic.upper());
         _extend_hline(m_active_lo_name, time, m_logic.lower());
         _extend_hline(m_active_bup_name, time, m_logic.break_up());
         _extend_hline(m_active_blo_name, time, m_logic.break_dn());
      }

      // ブレイク確定で固定
      if (current_state == (int)STATE_BREAK && m_prev_state == (int)STATE_WAIT) {
         _extend_hline(m_active_up_name, time, m_logic.upper());
         _extend_hline(m_active_lo_name, time, m_logic.lower());
         _extend_hline(m_active_bup_name, time, m_logic.break_up());
         _extend_hline(m_active_blo_name, time, m_logic.break_dn());
         _clear_active_names();
      }

      // ZigZagドット
      if (current_state == (int)STATE_BREAK && m_logic.zig_new_peak()) {
         datetime z_t = m_logic.zig_peak_time();
         double   z_v = m_logic.zig_peak_val();
         int      z_d = m_logic.zig_peak_dir();
         bool     is_up = m_logic.is_break_up();
         
         color col = Col_ZigMain;
         if (current_count <= 2) { // 最初のピーク確定（カウント1〜2）を確実に赤く
            if (is_up && z_d == -1) col = Col_ZigBreak;
            if (!is_up && z_d == 1) col = Col_ZigBreak;
         }
         
         string ts = TimeToString(z_t, TIME_DATE|TIME_MINUTES|TIME_SECONDS);
         _draw_dot(m_prefix + "ZigPeak_" + ts, z_t, z_v, col, Siz_Zig);
      }

      if (current_state == STATE_SQUEEZE && m_prev_state != STATE_SQUEEZE) {
         _clear_active_names();
      }

      m_prev_state = (int)current_state;
      m_prev_count = current_count;
   }

   void _create_hline(string name, datetime t1, datetime t2, double price, color col, ENUM_LINE_STYLE style, int width) {
      if(ObjectFind(0, name) < 0) {
         ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
         ObjectSetInteger(0, name, OBJPROP_COLOR, col);
         ObjectSetInteger(0, name, OBJPROP_STYLE, style);
         ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
         ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
      }
   }

   void _extend_hline(string name, datetime time, double price) {
      if (name != "" && ObjectFind(0, name) >= 0) {
         ObjectMove(0, name, 1, time, price);
      }
   }
   
   void _draw_dot(string name, datetime time, double price, color col, int size) {
      if(ObjectFind(0, name) < 0) {
         ObjectCreate(0, name, OBJ_TEXT, 0, time, price);
         ObjectSetString(0, name, OBJPROP_TEXT, "●");
         ObjectSetInteger(0, name, OBJPROP_COLOR, col);
         ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
         ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_CENTER);
      }
   }
};

RangeBreakRatioActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, StateBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, CountBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, Dummy1, INDICATOR_CALCULATIONS);
   SetIndexBuffer(3, Dummy2, INDICATOR_CALCULATIONS);
   ArraySetAsSeries(StateBuffer, true);
   ArraySetAsSeries(CountBuffer, true);
   
   g_trader      = new Trader();
   g_data_client = new DataClient();
   g_actor       = new RangeBreakRatioActor();
   g_trader.add_actor(g_actor);

   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, "RBR_" + Unique_ID + "_");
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
   if (g_trader == NULL) return 0;
   static bool s_started = false;
   if (!s_started) { g_trader.start(); s_started = true; }
   g_trader.handle_tick();
   return rates_total;
}
