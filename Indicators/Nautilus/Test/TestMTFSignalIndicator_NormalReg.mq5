//+------------------------------------------------------------------+
//|                               TestMTFSignalIndicator_NormalReg.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property indicator_separate_window 
#property indicator_minimum 0
#property indicator_maximum 4
#property indicator_buffers 6
#property indicator_plots   3

#property indicator_label1  "M5 Signal"
#property indicator_type1   DRAW_COLOR_ARROW
#property indicator_color1  clrLime, clrRed, clrGray
#property indicator_width1  2

#property indicator_label2  "M15 Signal"
#property indicator_type2   DRAW_COLOR_ARROW
#property indicator_color2  clrLime, clrRed, clrGray
#property indicator_width2  2

#property indicator_label3  "Combined MTF Signal"
#property indicator_type3   DRAW_COLOR_ARROW
#property indicator_color3  clrLime, clrRed, clrGray
#property indicator_width3  2

#include <nautilus/core.mqh>
#include <nautilus/MTFTypes.mqh>
#include <nautilus/MTFBundlePublisher.mqh>
#include <nautilus/Signal.mqh>
#include <nautilus/signals/MATrendSignal.mqh>

// --- Buffers
double BufferM5Val[], BufferM5Col[];
double BufferM15Val[], BufferM15Col[];
double BufferCombVal[], BufferCombCol[];

// --- Forward Globals
class CMTFSignalActor;
CMTFBundleProvider  *g_bp   = NULL;
CMTFBundlePublisher *g_pub  = NULL;

// --- Actor Class
class CMTFSignalActor : public Actor
{
private:
    CMATrendSignal     *m_ma_m5;
    CMATrendSignal     *m_ma_m15;

public:
    CMTFSignalActor() : Actor("NormalRegMTF")
    {
        m_ma_m5 = new CMATrendSignal(14);
        m_ma_m15 = new CMATrendSignal(14);
    }
    
    ~CMTFSignalActor()
    {
        if(CheckPointer(m_ma_m5) == POINTER_DYNAMIC) delete m_ma_m5;
        if(CheckPointer(m_ma_m15) == POINTER_DYNAMIC) delete m_ma_m15;
    }
    
    virtual void on_start() override
    {
        // 1. 各時間軸へのインジケータ登録 (これだけで handle_bar が自動で呼ばれるようになる)
       //STFSelection sel_m5; sel_m5.use_m1 = sel_m5.use_m15 = sel_m5.use_h1 = sel_m5.use_h4 = sel_m5.use_d1 = false; sel_m5.use_m5 = true;
        BarType bt(_Symbol, PERIOD_M5);
 register_indicator_for_bars(bt, m_ma_m5);
  BarType bt2(_Symbol, PERIOD_M15);
 register_indicator_for_bars(bt2, m_ma_m15);
      //  STFSelection sel_m15; sel_m15.use_m1 = sel_m15.use_m5 = sel_m15.use_h1 = sel_m15.use_h4 = sel_m15.use_d1 = false; sel_m15.use_m15 = true;
       // addindicatorMTF(m_ma_m15, sel_m15);

        // 2. 購読設定
        subscribe_bars(_Symbol, PERIOD_M1);
        subscribe_bars(_Symbol, PERIOD_M5);
        subscribe_bars(_Symbol, PERIOD_M15);
        
        // 3. Bundle完成通知を購読
        subscribe_bundle_complete(_Symbol);
    }

    // 手動でのon_bar実装を削除 (addindicatorMTFにより自動化)
    virtual void on_bar(const Bar &bar) override {}
    virtual void on_historical_data(const Bar &bar, string sender_id = "") override {}

    /**
     * @brief 全時間軸の同期が完了したタイミングで呼ばれる
     */
    virtual void on_bundle_complete(datetime time, bool historical) override
    {
    //Print("time:",time);
        _draw_at(time);
         // Print("Err");
    }

private:

   void _draw_at(datetime bar_time)
   {
   // Print("_draw_at:");
      if(g_bp == NULL){ 
       // Print("g_bp == NULL:");
      return;}
      
      // Dynamic版の time[i] と等価なインデックスを取得
      int chart_idx = g_bp.GetBarShift(_Period, bar_time-60*_Period);
      if(chart_idx < 0 || chart_idx >= ArraySize(BufferM5Val)){    Print("chart_idx:",chart_idx,"ArraySize:",ArraySize(BufferM5Val)); return;}

      int sig_m5 = 0;
      int sig_m15 = 0;

      // 1. M5表示
      if(m_ma_m5.initialized()) {
         sig_m5 = (int)m_ma_m5.value();
         //Print("m_ma_m5:",m_ma_m5.value());
         BufferM5Val[chart_idx] = 3.0;
         BufferM5Col[chart_idx] = (sig_m5 == 1) ? 0 : (sig_m5 == -1 ? 1 : 2);
      } else {
      // Print("Err  if(m_ma_m5.initialized()) {");
         BufferM5Val[chart_idx] = EMPTY_VALUE;
      }
      
      // 2. M15表示
      if(m_ma_m15.initialized()) {
         sig_m15 = (int)m_ma_m15.value();
          // Print("sig_m15:",m_ma_m15.value());
         BufferM15Val[chart_idx] = 2.0;
         BufferM15Col[chart_idx] = (sig_m15 == 1) ? 0 : (sig_m15 == -1 ? 1 : 2);
      } else {
      // Print("Err if(m_ma_m15.initialized()) {");
         BufferM15Val[chart_idx] = EMPTY_VALUE;
      }
      
      // 3. Combined判定 (M5とM15の両方が等しい方向を向いているときのみ信号を出す)
      if(m_ma_m5.initialized() && m_ma_m15.initialized()) {
         int sig_comb = (sig_m5 == sig_m15) ? sig_m5 : 0;
         BufferCombVal[chart_idx] = 1.0;
         BufferCombCol[chart_idx] = (sig_comb == 1) ? 0 : (sig_comb == -1 ? 1 : 2);
      } else {
       //Print("Err if(m_ma_m5.initialized() && m_ma_m15.initialized())");
         BufferCombVal[chart_idx] = EMPTY_VALUE;
      }
   }
};

CMTFSignalActor     *g_actor = NULL;

int OnInit()
{
    SetIndexBuffer(0, BufferM5Val, INDICATOR_DATA);
    SetIndexBuffer(1, BufferM5Col, INDICATOR_COLOR_INDEX);
    SetIndexBuffer(2, BufferM15Val, INDICATOR_DATA);
    SetIndexBuffer(3, BufferM15Col, INDICATOR_COLOR_INDEX);
    SetIndexBuffer(4, BufferCombVal, INDICATOR_DATA);
    SetIndexBuffer(5, BufferCombCol, INDICATOR_COLOR_INDEX);
    
    ArraySetAsSeries(BufferM5Val, true);
    ArraySetAsSeries(BufferM5Col, true);
    ArraySetAsSeries(BufferM15Val, true);
    ArraySetAsSeries(BufferM15Col, true);
    ArraySetAsSeries(BufferCombVal, true);
    ArraySetAsSeries(BufferCombCol, true);
    
    for(int i=0; i<3; i++) {
        PlotIndexSetInteger(i, PLOT_ARROW, 159);
        PlotIndexSetDouble(i, PLOT_EMPTY_VALUE, EMPTY_VALUE);
    }

    // 1. 同期・配信システムの初期化
    STFSelection tf_sel;
    tf_sel.use_m1  = true;
    tf_sel.use_m5  = true;
    tf_sel.use_m15 = true;
    tf_sel.use_h1  = false;
    tf_sel.use_h4  = false;
    tf_sel.use_d1  = false;
    
    g_bp  = new CMTFBundleProvider("MQLBasic\\CustomBarSync\\ProviderBar", false, tf_sel, 5000);
    g_pub = new CMTFBundlePublisher(g_bp);
    
    // 2. Actorの生成と開始
    g_actor = new CMTFSignalActor();
    g_actor.on_start();
    
    return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
    if(g_bp    != NULL) { delete g_bp;    g_bp    = NULL; }
    if(g_pub   != NULL) { delete g_pub;   g_pub   = NULL; }
    if(g_actor != NULL) { delete g_actor; g_actor = NULL; }
    MessageBus::ReleaseInstance();
}

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[])
{
    if(g_pub == NULL) return 0;
    
    if(prev_calculated == 0) {
        ArrayInitialize(BufferM5Val, EMPTY_VALUE);
        ArrayInitialize(BufferM15Val, EMPTY_VALUE);
        ArrayInitialize(BufferCombVal, EMPTY_VALUE);
    }

    g_pub.Update();
    
    return(rates_total);
}
