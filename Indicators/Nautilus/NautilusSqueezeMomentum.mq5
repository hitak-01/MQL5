//+------------------------------------------------------------------+
//|                                     NautilusSqueezeMomentum.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property description "Squeeze Momentum Indicator (Nautilus版 / LazyBear移植)"

#property indicator_separate_window

#property indicator_buffers 4
#property indicator_plots   2

//--- ヒストグラム（モメンタム）
#property indicator_label1  "SqueezeMomentum"
#property indicator_type1   DRAW_COLOR_HISTOGRAM
#property indicator_color1  clrLimeGreen, clrGreen, clrRed, clrMaroon
#property indicator_style1  STYLE_SOLID
#property indicator_width1  3

//--- ライン（squeeze 状態）
#property indicator_label2  "SqueezeState"
#property indicator_type2   DRAW_COLOR_LINE
#property indicator_color2  clrDodgerBlue, clrBlack, clrGray
#property indicator_style2  STYLE_SOLID
#property indicator_width2  5

//--- Inputs
//--- Inputs
input int    BB_Period        = 20;    // BB期間
input double BB_Multiplier    = 2.0;   // BB乗数
input int    KC_Period        = 20;    // KC期間
input double KC_Multiplier    = 1.5;   // KC乗数
input bool   KC_Use_ATR       = true;  // KC: ATR使用(false=High-Low)
input int    KC_ATR_Period    = 0;     // KC ATR期間(0=KC期間と同じ)
input int    KC_ATR_Shift     = 0;     // KC ATRシフト(0=当期,1=1本前,...)
input ENUM_MA_METHOD MA_Method      = MODE_SMA; // 平滑化方式 (SMA/EMA)

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>
#include <Nautilus/Indicators/SqueezeMomentum.mqh>

// Global variables
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

double MomBuffer[];     // ヒストグラム値
double MomColorBuf[];   // ヒストグラム色
double LineBuffer[];    // ライン値（常に 0）
double LineColorBuf[];  // ライン色（squeeze 状態）

//+------------------------------------------------------------------+
//| Strategy Actor
//+------------------------------------------------------------------+
class SqueezeMomentumStrategy : public Actor
{
private:
   CSqueezeMomentum *m_sqz;

public:
   SqueezeMomentumStrategy(int bb_p, double bb_m, int kc_p, double kc_m, bool kc_atr, int kc_atr_p, int kc_atr_s, ENUM_MA_METHOD method)
      : Actor("SqueezeMomentumActor")
   {
      m_sqz = new CSqueezeMomentum(bb_p, bb_m, kc_p, kc_m, kc_atr, kc_atr_p, kc_atr_s, method);
   }

   ~SqueezeMomentumStrategy()
   {
      if (CheckPointer(m_sqz) == POINTER_DYNAMIC) delete m_sqz;
   }

   virtual void on_start() override
   {
      subscribe_bars(_Symbol, _Period);
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_sqz);
      request_bars(bt, 10000);
   }

   virtual void on_bar(const Bar &bar) override                         { _draw(bar); }
   virtual void on_historical_data(const Bar &bar, string sid = "")  override { _draw(bar); }

private:
   void _draw(const Bar &bar)
   {
      if (!m_sqz.initialized()) return;

      datetime ts = (datetime)(bar.ts_event / 1000000000LL);
      int idx = iBarShift(_Symbol, _Period, ts, false);
      int sz  = ArraySize(MomBuffer);
      if (idx < 0 || idx >= sz) return;

      MomBuffer[idx]    = m_sqz.momentum();
      MomColorBuf[idx]  = (double)m_sqz.momentum_color();
      LineBuffer[idx]   = 0.0;
      LineColorBuf[idx] = (double)m_sqz.squeeze_color();
   }
};

SqueezeMomentumStrategy *g_actor = NULL;

//+------------------------------------------------------------------+
int OnInit()
{
   IndicatorSetString(INDICATOR_SHORTNAME, "SQZMOM_NT");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits + 2);

   SetIndexBuffer(0, MomBuffer,    INDICATOR_DATA);
   SetIndexBuffer(1, MomColorBuf,  INDICATOR_COLOR_INDEX);
   SetIndexBuffer(2, LineBuffer,   INDICATOR_DATA);
   SetIndexBuffer(3, LineColorBuf, INDICATOR_COLOR_INDEX);

   ArraySetAsSeries(MomBuffer,    true);
   ArraySetAsSeries(MomColorBuf,  true);
   ArraySetAsSeries(LineBuffer,   true);
   ArraySetAsSeries(LineColorBuf, true);

   ArrayInitialize(MomBuffer,    EMPTY_VALUE);
   ArrayInitialize(MomColorBuf,  0);
   ArrayInitialize(LineBuffer,   0.0);
   ArrayInitialize(LineColorBuf, 0);

   g_trader      = new Trader();
   g_data_client = new DataClient();

   g_actor = new SqueezeMomentumStrategy(BB_Period, BB_Multiplier,
                                          KC_Period, KC_Multiplier,
                                          KC_Use_ATR, KC_ATR_Period, KC_ATR_Shift, MA_Method);
   g_trader.add_actor(g_actor);

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if (CheckPointer(g_trader)      != POINTER_INVALID) { delete g_trader;      g_trader      = NULL; }
   if (CheckPointer(g_data_client) != POINTER_INVALID) { delete g_data_client; g_data_client = NULL; }
   MessageBus::ReleaseInstance();
}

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
   if (g_trader == NULL) return 0;
   static bool s_started = false;
   if (!s_started) { g_trader.start(); s_started = true; }
   g_trader.handle_tick();
   return rates_total;
}
