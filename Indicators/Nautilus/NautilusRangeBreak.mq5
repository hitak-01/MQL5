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

input int    BB_Period        = 20;    // BB期間
input double BB_Multiplier    = 2.0;   // BB乗数
input int    KC_Period        = 20;    // KC期間
input double KC_Multiplier    = 1.5;   // KC乗数
input bool   KC_Use_ATR       = true;  // KC: ATR使用(false=High-Low)
input double BB_BREAK_M       = 1.5;   // ブレイク乗数 (BB幅 * BB_BREAK_M)
input double ZIG_MULT         = 0.5;   // ZigZag閾値 (BB幅 * ZIG_MULT)
input int    KC_ATR_Period    = 0;     // KC ATR期間(0=KC期間と同じ)
input int    KC_ATR_Shift     = 0;     // KC ATRシフト
input ENUM_MA_METHOD MA_Method      = MODE_SMA; // 平滑化方式 (SMA/EMA)
input int    Request_Bars     = 10000;

//--- UI Settings (Colors and Sizes)
input string Unique_ID     = "1";      // Instance Unique ID
input color  Col_Range     = clrAqua;  // Range Line Color
input int    Wid_Range     = 1;        // Range Line Width
input color  Col_BreakLine = clrRed;   // Break Line Color
input int    Wid_BreakLine = 1;        // Break Line Width
input color  Col_ZigMain   = clrGold;  // Zig Point Color
input color  Col_ZigBreak  = clrRed;   // Break-side Zig Point Color
input int    Siz_Zig       = 12;       // Zig Point Size

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/Patterns/CRangeBreak.mqh>

Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

class RangeBreakActor : public Actor
{
private:
   CRangeBreak *m_logic;
   bool         m_init_done;
   int          m_prev_state;
   int          m_prev_count;
   
   string       m_prefix;
   string       m_active_up_name;
   string       m_active_lo_name;
   string       m_active_bup_name;
   string       m_active_blo_name;

public:
   RangeBreakActor() : Actor("RangeBreakActor"), m_init_done(false), m_prev_state(-1), m_prev_count(0)
   {
      m_logic = new CRangeBreak(BB_Period, BB_Multiplier, KC_Period, KC_Multiplier, KC_Use_ATR,
                                BB_BREAK_M, ZIG_MULT, KC_ATR_Period, KC_ATR_Shift, MA_Method);
      m_prefix = "RB_" + Unique_ID + "_";
      _clear_active_names();
   }
   
   ~RangeBreakActor() { delete m_logic; }
   
   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_logic);
      request_bars(bt, Request_Bars);
   }

   virtual void on_bar(const Bar &bar) override { _update(bar); }
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override { _update(bar); }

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

      // WAITに入った瞬間に、スクイーズ開始点からの完全な水平ラインを描画開始
      if (current_state == STATE_WAIT && m_prev_state == STATE_SQUEEZE) {
         string ts = TimeToString(m_logic.squeeze_start(), TIME_DATE|TIME_MINUTES|TIME_SECONDS);
         m_active_up_name = m_prefix + "RangeUp_" + ts;
         m_active_lo_name = m_prefix + "RangeLo_" + ts;
         m_active_bup_name = m_prefix + "BreakUp_" + ts;
         m_active_blo_name = m_prefix + "BreakLo_" + ts;
         
         datetime t0 = m_logic.squeeze_start();
         double p_up = m_logic.upper();
         double p_lo = m_logic.lower();
         double b_up = m_logic.break_up();
         double b_lo = m_logic.break_dn();
         
         _create_hline(m_active_up_name, t0, time, p_up, Col_Range, STYLE_SOLID, Wid_Range);
         _create_hline(m_active_lo_name, t0, time, p_lo, Col_Range, STYLE_SOLID, Wid_Range);
         _create_hline(m_active_bup_name, t0, time, b_up, Col_BreakLine, STYLE_DOT, Wid_BreakLine);
         _create_hline(m_active_blo_name, t0, time, b_lo, Col_BreakLine, STYLE_DOT, Wid_BreakLine);
      }

      // 進行中 (WAIT) は現在のバーまで水平のまま延長
      if (current_state == STATE_WAIT) {
         if (m_active_up_name != "")  _extend_hline(m_active_up_name, time, m_logic.upper());
         if (m_active_lo_name != "")  _extend_hline(m_active_lo_name, time, m_logic.lower());
         if (m_active_bup_name != "") _extend_hline(m_active_bup_name, time, m_logic.break_up());
         if (m_active_blo_name != "") _extend_hline(m_active_blo_name, time, m_logic.break_dn());
      }

      // ブレイクの瞬間：ラインの延長を確定（停止）させる。
      if (current_state == STATE_BREAK && m_prev_state == STATE_WAIT) {
         _extend_hline(m_active_up_name, time, m_logic.upper());
         _extend_hline(m_active_lo_name, time, m_logic.lower());
         _extend_hline(m_active_bup_name, time, m_logic.break_up());
         _extend_hline(m_active_blo_name, time, m_logic.break_dn());
         _clear_active_names(); // 以降は ObjectMove しない
      }

      // ZigZagのピーク（最高値/最安値）が確定した瞬間：ドットを描画
      if (current_state == STATE_BREAK && m_logic.zig_new_peak()) {
         datetime zig_time = m_logic.zig_peak_time();
         double   zig_val  = m_logic.zig_peak_val(); // HighまたはLowの値
         int      zig_dir  = m_logic.zig_peak_dir(); // -1=High確定, 1=Low確定
         
         // ブレイク方向の判定
         bool break_up = m_logic.is_break_up();
         
         // 最初の確定ポイント（Count 2）のみ、ブレイク方向と同じなら専用色、それ以外は通常色
         color col = Col_ZigMain;
         if (current_count == 2) {
            if (break_up && zig_dir == -1) col = Col_ZigBreak; // 上ブレイク直後の最初の山
            if (!break_up && zig_dir == 1) col = Col_ZigBreak; // 下ブレイク直後の最初の谷
         }
         
         string ts = TimeToString(zig_time, TIME_DATE|TIME_MINUTES|TIME_SECONDS);
         
         // 確定した点にドットを描画
         _draw_dot(m_prefix + "ZigPeak_" + ts, zig_time, zig_val, col, Siz_Zig);
      }

      // ロジックがリセット（SQUEEZEに戻った）されたら名前をクリアして延長を止める
      if (current_state == STATE_SQUEEZE && m_prev_state == STATE_WAIT) {
         _clear_active_names();
      }

      m_prev_state = current_state;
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
      if (name != "") {
         ObjectMove(0, name, 0, ObjectGetInteger(0, name, OBJPROP_TIME, 0), price); // 始点価格を固定
         ObjectMove(0, name, 1, time, price); // 終点時間を現在に、価格を始点と同じに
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

RangeBreakActor *g_actor = NULL;

int OnInit()
{
   SetIndexBuffer(0, StateBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, CountBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, Dummy1, INDICATOR_CALCULATIONS);
   SetIndexBuffer(3, Dummy2, INDICATOR_CALCULATIONS);
   ArraySetAsSeries(StateBuffer, true);
   ArraySetAsSeries(CountBuffer, true);
   
   g_trader = new Trader();
   g_data_client = new DataClient(); 
   g_actor = new RangeBreakActor();
   g_trader.add_actor(g_actor); 
   
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   string prefix = "RB_" + Unique_ID + "_";
   ObjectsDeleteAll(0, prefix);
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
