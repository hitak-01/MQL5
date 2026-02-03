//+------------------------------------------------------------------+
//|                                             TestMABackfill.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrRed
#property indicator_style1  STYLE_SOLID

// Plot buffer for visual verification
double ExtMABuffer[];

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh> // Essential for request_bars handling

//--- Globals
Trader      *g_trader      = NULL;
DataClient  *g_data_client = NULL;

//+------------------------------------------------------------------+
//| Simple Moving Average Actor                                      |
//+------------------------------------------------------------------+
class MAActor : public Actor
{
private:
   int            m_period;
   double         m_prices[]; // Simple circular buffer replacement using array
   int            m_count;

public:
   MAActor(int period) : Actor("MAActor", (ENUM_TIMEFRAMES)_Period), m_period(period), m_count(0) 
   {
      ArrayResize(m_prices, m_period);
      ArrayInitialize(m_prices, 0.0);
   }
   
   virtual void on_start() override
   {
      // 1. Subscribe to Live Feed
      subscribe_bars(_Symbol, (ENUM_TIMEFRAMES)_Period);
      PrintFormat("[MAActor] Subscribed to Live Feed: %s %s", _Symbol, EnumToString((ENUM_TIMEFRAMES)_Period));
      
      // 2. Proactively Request History (Backfill)
      // This demonstrates the "Request -> Respond" parity flow
      int history_depth = 100;
      PrintFormat("[MAActor] Requesting %d bars of history...", history_depth);
      request_bars(BarType(_Symbol, (ENUM_TIMEFRAMES)_Period), history_depth);
   }

   virtual void handle_bar(const Bar &bar, bool historical, string sender_id = "") override
   {
      // Seamlessly handle both Historical and Live bars here
      
      // 1. Shift buffer
      for(int i = m_period - 1; i > 0; i--) m_prices[i] = m_prices[i-1];
      m_prices[0] = bar.close;
      if(m_count < m_period) m_count++;
      
      // 2. Calculate SMA
      double sma = 0.0;
      bool fully_calculated = (m_count >= m_period);
      
      if (fully_calculated)
      {
         double sum = 0.0;
         for(int i = 0; i < m_period; i++) sum += m_prices[i];
         sma = sum / m_period;
         
         // Visual update (approximate for indicator buffer, mainly for logs)
         // Note: In a real indicator, we'd map this to current buffer index, 
         // but since Actor receives data asynchronously, strict buffer mapping 
         // requires linking timestamp to buffer index. 
         // For this test, we rely on Logs.
      }
      
      // 3. Log Output
      PrintFormat("[MAActor] Time: %s | Hist: %-3s | Close: %.5f | SMA(%d): %s", 
                  TimeToString((datetime)bar.ts_event), 
                  historical ? "YES" : "NO", 
                  bar.close, 
                  m_period,
                  fully_calculated ? DoubleToString(sma, 5) : "N/A");
                  
      // Chain to base (observers)
      Actor::handle_bar(bar, historical, sender_id);
   }
   
   virtual void on_bar(const Bar &bar) override {} // No-op, using handle_bar for unified flow
};

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   SetIndexBuffer(0, ExtMABuffer, INDICATOR_DATA);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0.0);
   
   Print("--- Starting MA Backfill Test ---");
   
   // 1. Initialize Engine Components
   g_trader = new Trader();
   g_data_client = new DataClient(); // CRITICAL: This enables request_bars
   
   // 2. Register Actor
   MAActor *actor = new MAActor(14); // 14-period SMA
   g_trader.add_actor(actor); // add_actor calls on_start() which triggers request_bars()
   
   g_trader.start();
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_trader != NULL) { delete g_trader; g_trader = NULL; }
   if(g_data_client != NULL) { delete g_data_client; g_data_client = NULL; }
   MessageBus::ReleaseInstance();
   Print("--- MA Backfill Test Finished ---");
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
   if(g_trader == NULL) return 0;

   // Forward live ticks to Trader to drive "Live" (non-historical) bars
   g_trader.handle_tick();
   
   return(rates_total);
}
//+------------------------------------------------------------------+
