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

input int    BB_Period    = 20;
input double BB_Dev       = 2.0;
input double KC_Mult      = 1.5;
input double BB_BREAK_M   = 1.5;
input double ZIG_MULT     = 0.5;    // ZigZag閾値 = BB幅 × ZIG_MULT
input int    Request_Bars = 5000;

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
   
   string       m_active_up_name;
   string       m_active_lo_name;
   string       m_active_bup_name;
   string       m_active_blo_name;

public:
   RangeBreakActor() : Actor("RangeBreakActor"), m_init_done(false), m_prev_state(-1), m_prev_count(0)
   {
      m_logic = new CRangeBreak(BB_Period, BB_Dev, KC_Mult, BB_BREAK_M, ZIG_MULT);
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
         m_active_up_name = "RB_RangeUp_" + ts;
         m_active_lo_name = "RB_RangeLo_" + ts;
         m_active_bup_name = "RB_BreakUp_" + ts;
         m_active_blo_name = "RB_BreakLo_" + ts;
         
         datetime t0 = m_logic.squeeze_start();
         double p_up = m_logic.upper();
         double p_lo = m_logic.lower();
         double b_up = m_logic.break_up();
         double b_lo = m_logic.break_dn();
         
         _create_hline(m_active_up_name, t0, time, p_up, clrAqua, STYLE_SOLID);
         _create_hline(m_active_lo_name, t0, time, p_lo, clrAqua, STYLE_SOLID);
         _create_hline(m_active_bup_name, t0, time, b_up, clrRed, STYLE_DOT);
         _create_hline(m_active_blo_name, t0, time, b_lo, clrRed, STYLE_DOT);
      }

      // 進行中 (WAIT) は現在のバーまで水平のまま延長
      if (current_state == STATE_WAIT) {
         if (m_active_up_name != "")  _extend_hline(m_active_up_name, time, m_logic.upper());
         if (m_active_lo_name != "")  _extend_hline(m_active_lo_name, time, m_logic.lower());
         if (m_active_bup_name != "") _extend_hline(m_active_bup_name, time, m_logic.break_up());
         if (m_active_blo_name != "") _extend_hline(m_active_blo_name, time, m_logic.break_dn());
      }

      // ブレイクの瞬間にラインを確定（延長停止）
      if (current_state == STATE_BREAK && m_prev_state == STATE_WAIT) {
         _extend_hline(m_active_up_name, time, m_logic.upper());
         _extend_hline(m_active_lo_name, time, m_logic.lower());
         _extend_hline(m_active_bup_name, time, m_logic.break_up());
         _extend_hline(m_active_blo_name, time, m_logic.break_dn());
         _clear_active_names(); // 以降は ObjectMove しない
         
         // Count 1: ブレイク境界値に●を描画
         double break_price = (bar.close > m_logic.break_up()) ? m_logic.break_up() : m_logic.break_dn();
         _draw_dot("RB_Dot_C1_" + TimeToString(time, TIME_DATE|TIME_MINUTES|TIME_SECONDS),
                   time, break_price, clrRed);
      }

      // Count 2以降: ZigZag転換確定時に●を描画
      if (current_state == STATE_BREAK && current_count > m_prev_count && current_count >= 2) {
         datetime zig_time = m_logic.zig_peak_time();
         double   zig_val  = m_logic.zig_peak_val();
         int      zig_dir  = m_logic.zig_peak_dir();
         
         string ts = TimeToString(zig_time, TIME_DATE|TIME_MINUTES|TIME_SECONDS);
         
         // Zig確定点に●（金色）
         _draw_dot("RB_Zig_" + ts + "_C" + IntegerToString(current_count),
                   zig_time, zig_val, clrGold);
      }

      m_prev_state = current_state;
      m_prev_count = current_count;
   }

   void _create_hline(string name, datetime t1, datetime t2, double price, color col, ENUM_LINE_STYLE style) {
      if(ObjectFind(0, name) < 0) {
         ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
         ObjectSetInteger(0, name, OBJPROP_COLOR, col);
         ObjectSetInteger(0, name, OBJPROP_STYLE, style);
         ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
      }
   }

   void _extend_hline(string name, datetime time, double price) {
      if (name != "") {
         ObjectMove(0, name, 0, ObjectGetInteger(0, name, OBJPROP_TIME, 0), price); // 始点価格を固定
         ObjectMove(0, name, 1, time, price); // 終点時間を現在に、価格を始点と同じに
      }
   }
   
   void _draw_dot(string name, datetime time, double price, color col) {
      if(ObjectFind(0, name) < 0) {
         ObjectCreate(0, name, OBJ_TEXT, 0, time, price);
         ObjectSetString(0, name, OBJPROP_TEXT, "●");
         ObjectSetInteger(0, name, OBJPROP_COLOR, col);
         ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 12);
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
   ObjectsDeleteAll(0, "RB_");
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
