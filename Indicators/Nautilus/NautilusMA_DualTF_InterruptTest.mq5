//+------------------------------------------------------------------+
//|                             NautilusMA_DualTF_InterruptTest.mq5  |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
//| テスト目的: HandleTick の実行を意図的に間引いて、                    |
//|            通信断・再接続による時間的非連続性をシミュレート           |
//+------------------------------------------------------------------+
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

// Plot 1: Current Timeframe SMA
#property indicator_label1  "Base SMA"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  2

// Plot 2: Higher Timeframe SMA
#property indicator_label2  "Higher TF SMA"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrTomato
#property indicator_width2  2
#property indicator_style2  STYLE_DOT

#include "../Include/Nautilus/Trader.mqh"
#include "../Include/Nautilus/Indicators/SMA.mqh"
#include "../Include/Nautilus/DataClient.mqh"

// --- input parameters
input int InpPeriod = 20;             // SMA Period
input ENUM_TIMEFRAMES InpHigherTF = PERIOD_H1; // Higher Timeframe
input int InpWarmup = 100;            // Warmup bars

// --- 🔥 テスト用パラメータ: HandleTick の実行制御
input int InpSkipPattern = 3;         // Skip Pattern (N回に1回だけ実行)
input int InpMinSkipMs = 5000;        // 最小スキップ時間(ms) - この時間経過後は必ず実行
input bool InpEnableRandomSkip = false; // ランダムスキップを有効化

// --- indicator buffers
double BufferBaseSMA[];
double BufferHTFSMA[];

/**
 * CSMATFVisualizerActor
 * Calculates SMA for multiple timeframes and maps them to the appropriate MQL5 buffers.
 * Now uses a single Actor instance to manage everything (Nautilus Parity).
 */
class CSMATFVisualizerActor : public CActor
{
private:
   CSMA*             m_base_sma;
   CSMA*             m_htf_sma;
   ENUM_TIMEFRAMES   m_htf;

public:
   CSMATFVisualizerActor(int period, ENUM_TIMEFRAMES htf) : CActor("DualTFVisualizer", PERIOD_CURRENT)
   {
      m_htf = htf;
      
      // 1. Current TF SMA
      m_base_sma = new CSMA(period);
      subscribe_bars(_Symbol, _Period);
      BarType bt_base(_Symbol, _Period);
      register_indicator_for_bars(bt_base, m_base_sma);
      
      // 2. Higher TF SMA
      if(htf != _Period)
      {
         m_htf_sma = new CSMA(period);
         subscribe_bars(_Symbol, htf);
         BarType bt_htf(_Symbol, htf);
         register_indicator_for_bars(bt_htf, m_htf_sma);
      }
      else m_htf_sma = NULL;
   }
   
   ~CSMATFVisualizerActor() 
   { 
      if(CheckPointer(m_base_sma) == POINTER_DYNAMIC) delete m_base_sma;
      if(CheckPointer(m_htf_sma) == POINTER_DYNAMIC) delete m_htf_sma;
   }

   virtual void on_message(const Message &msg) override
   {
      // 1. Let parent route the bars to indicators automatically (Nautilus style!)
      CActor::on_message(msg);

      // 2. Map calculated values to MQL5 chart buffers
      if(StringFind(msg.topic, "data.bars.") == 0)
      {
         CBar* cb = (CBar*)msg.data;
         datetime bar_time = (datetime)cb.data.ts_event;
         
         // Use the new timeframe field for reliable identification
         bool is_htf = (cb.data.bar_type.timeframe == (int)m_htf && m_htf != _Period);
         
         double val = is_htf ? m_htf_sma.value() : m_base_sma.value();
         
         if(val == 0) return;

         // Mapping logic
         int start_idx = iBarShift(_Symbol, _Period, bar_time, false);
         if(start_idx < 0) return;
         
         // For HTF, we horizontalize the value across all base bars until the next one.
         // During backfill, filling back to 0 is okay as it will be overwritten by newer bars.
         int end_idx = is_htf ? 0 : start_idx; 
         
         for(int i = end_idx; i <= start_idx; i++)
         {
            if(i < 0 || i >= ArraySize(BufferBaseSMA)) continue;
            if(!is_htf) BufferBaseSMA[i] = val;
            else        BufferHTFSMA[i] = val;
         }
      }
   }
   
   virtual void on_start() override
   {
      Print("[Actor] on_start: Requesting bars...");
      BarType bt_base(_Symbol, _Period); 
      request_bars(bt_base, InpWarmup);
      
      if(m_htf != _Period)
      {
         BarType bt_htf(_Symbol, m_htf);
         request_bars(bt_htf, InpWarmup);
      }
   }
};

// --- Globals
Trader*     G_ENGINE = NULL;
DataClient* G_DATA_CLIENT = NULL;

// --- 🔥 テスト用グローバル変数: HandleTick 実行制御
int         G_TICK_COUNTER = 0;       // OnCalculate 呼び出しカウンタ
datetime    G_LAST_EXECUTION = 0;     // 最後に HandleTick を実行した時刻

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   PrintFormat("[InterruptTest] OnInit for %s, HTF=%s", _Symbol, EnumToString(InpHigherTF));
   PrintFormat("[InterruptTest] Skip Pattern=%d, MinSkipMs=%d, RandomSkip=%s", 
               InpSkipPattern, InpMinSkipMs, InpEnableRandomSkip ? "ON" : "OFF");
   
   SetIndexBuffer(0, BufferBaseSMA, INDICATOR_DATA);
   SetIndexBuffer(1, BufferHTFSMA, INDICATOR_DATA);
   
   // --- Fix: Ensure buffers are addressed as series ([0] is newest)
   // to align with iBarShift and Nautilus logic.
   ArraySetAsSeries(BufferBaseSMA, true);
   ArraySetAsSeries(BufferHTFSMA, true);
   
   // Step 1: Initialize Engine
   G_ENGINE = new Trader(_Period);
   
   // Step 2: Add Higher Timeframe support to Engine
   if(InpHigherTF != _Period)
      G_ENGINE.add_bar_type(InpHigherTF);
   
   // Step 3: Add Single Actor for Dual TF (Nautilus Parity)
   G_ENGINE.add_actor(new CSMATFVisualizerActor(InpPeriod, InpHigherTF));
   
   // Step 4: Setup DataClient for history backfills
   G_DATA_CLIENT = new DataClient();
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   PrintFormat("[InterruptTest] OnDeinit - Total OnCalculate calls: %d", G_TICK_COUNTER);
   
   if(G_ENGINE != NULL)
   {
      G_ENGINE.stop();
      delete G_ENGINE;
   }
   if(G_DATA_CLIENT != NULL) delete G_DATA_CLIENT;
   
   MessageBus::ReleaseInstance();
}

//+------------------------------------------------------------------+
//| HandleTick 実行判定ロジック                                        |
//+------------------------------------------------------------------+
bool ShouldExecuteHandleTick()
{
   G_TICK_COUNTER++;
   
   datetime now = TimeCurrent();
   
   // 1. 初回は必ず実行
   if(G_LAST_EXECUTION == 0)
   {
      G_LAST_EXECUTION = now;
      Print("[InterruptTest] First execution - HandleTick EXECUTED");
      return true;
   }
   
   // 2. 最小スキップ時間を超えたら必ず実行
   int elapsed_ms = (int)((now - G_LAST_EXECUTION) * 1000);
   if(elapsed_ms >= InpMinSkipMs)
   {
      PrintFormat("[InterruptTest] Forced execution after %d ms - HandleTick EXECUTED", elapsed_ms);
      G_LAST_EXECUTION = now;
      return true;
   }
   
   // 3. ランダムスキップモード
   if(InpEnableRandomSkip)
   {
      int random_val = MathRand() % 100;
      bool should_execute = (random_val < 30); // 30% の確率で実行
      
      if(should_execute)
      {
         PrintFormat("[InterruptTest] Random execution (tick #%d) - HandleTick EXECUTED", G_TICK_COUNTER);
         G_LAST_EXECUTION = now;
      }
      else
      {
         PrintFormat("[InterruptTest] Random skip (tick #%d) - HandleTick SKIPPED", G_TICK_COUNTER);
      }
      
      return should_execute;
   }
   
   // 4. パターンスキップモード (N回に1回実行)
   bool should_execute = (G_TICK_COUNTER % InpSkipPattern == 0);
   
   if(should_execute)
   {
      PrintFormat("[InterruptTest] Pattern execution (tick #%d / %d) - HandleTick EXECUTED", 
                  G_TICK_COUNTER, InpSkipPattern);
      G_LAST_EXECUTION = now;
   }
   else
   {
      PrintFormat("[InterruptTest] Pattern skip (tick #%d / %d) - HandleTick SKIPPED", 
                  G_TICK_COUNTER, InpSkipPattern);
   }
   
   return should_execute;
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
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
   // --- 1. Lifecycle Start (Synchronous Warmup) ---
   // Start the engine in the first OnCalculate call to ensure buffers are allocated.
   static bool first_run = true;
   if(first_run)
   {
      if(G_ENGINE != NULL) G_ENGINE.start();
      first_run = false;
   }

   // --- 🔥 2. テスト用: HandleTick の実行を制御 ---
   // OnCalculate は毎回呼ばれるが、HandleTick は条件に応じてスキップ
   if(G_ENGINE != NULL && ShouldExecuteHandleTick())
   {
      G_ENGINE.handle_tick();
   }

   return(rates_total);
}
//+------------------------------------------------------------------+
