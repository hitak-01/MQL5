//+------------------------------------------------------------------+
//|                             TestIndicatorDataFlow_Intermittent.mq5 |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 1
#property indicator_plots   1

#property indicator_label1  "SMA"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrBlue
#property indicator_width1  2

#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/Indicators/SMA.mqh>

//--- indicator buffers
double BufferSMA[];

//--- global strategy instance
Trader *g_trader = NULL;

// Test Actor with SMA to verify State Recovery
class IntermittentActor : public Actor
{
private:
   CSMA *m_sma;
   
public:
   IntermittentActor() : Actor("IntermittentActor", PERIOD_CURRENT) {}
   
   virtual void on_start() override
   {
      // Subscribe to M1 bars
      subscribe_bars(_Symbol, PERIOD_M1);
      
      // Initialize SMA-10
      m_sma = new CSMA(10);
      
      // Register logic:
      BarType bt;
      bt.symbol = _Symbol;
      bt.spec.spec = EnumToString(PERIOD_M1);
      bt.timeframe = PERIOD_M1;
      
      register_indicator_for_bars(bt, m_sma);
      
      Print("[Actor] Subscribed to PERIOD_M1 and registered SMA(10)");
   }
   
   virtual void on_stop() override
   {
      if(CheckPointer(m_sma) == POINTER_DYNAMIC) delete m_sma;
   }

   virtual void handle_bar(const Bar &bar, bool historical, string sender_id = "") override
   {
      // Log Bar time and SMA value
      string origin = historical ? "HISTORICAL" : "LIVE";
      PrintFormat("[Actor] %s Bar: %s | SMA: %.5f | Count: %d", 
                  origin,
                  TimeToString((datetime)bar.ts_event), 
                  m_sma.value(),
                  m_sma.initialized() ? 10 : 0);
      
      // --- Visualization Logic ---
      if(m_sma.initialized())
      {
         int idx = iBarShift(_Symbol, _Period, (datetime)bar.ts_event, true);
         if(idx >= 0 && idx < ArraySize(BufferSMA))
         {
            BufferSMA[idx] = m_sma.value();
         }
      }
                  
      Actor::handle_bar(bar, historical, sender_id);
   }
   
   // No-op for other handlers
   virtual void on_bar(const Bar &bar) override {} 
};

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
   Print("--- Starting Intermittent Connectivity Test (Indicator) ---");
   Print("    Logic: Simulates 'Connection Loss' between Minute 15 and 20 of every hour.");
   
   // --- Indicator Buffer Mapping ---
   SetIndexBuffer(0, BufferSMA, INDICATOR_DATA);
   ArraySetAsSeries(BufferSMA, true);
   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0.0);
   
   // Initialize Trader (Engine)
   g_trader = new Trader();
   
   // Explicitly Register Timeframe
   g_trader.add_bar_type(PERIOD_M1);
   
   // Initialize and Register Actor
   IntermittentActor *actor = new IntermittentActor();
   g_trader.add_actor(actor);
   
   // Start
   g_trader.start();
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_trader != NULL)
   {
      g_trader.stop();
      delete g_trader;
      g_trader = NULL;
   }
   Print("--- Intermittent Connectivity Test Finished ---");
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

   // --- INTERMITTENT CONNECTIVITY SIMULATION ---
   // Simulate a "cable pull" for 5 minutes (Minute 15 to 19)
   MqlDateTime dt;
   TimeCurrent(dt);
   
   static bool s_is_disconnected = false;
   
   // Condition: Disconnect between minute 15 and 20 (e.g., 10:15:00 to 10:19:59)
   bool should_disconnect = (dt.min >= 15 && dt.min < 20);
   
   if(should_disconnect)
   {
      if(!s_is_disconnected)
      {
         PrintFormat("[Test] !!! CONNECTION LOST !!! (Simulated at %s)", TimeToString(TimeCurrent()));
         s_is_disconnected = true;
      }
      // DROP THE PACKET (Do not call handle_tick)
      return rates_total;
   }
   else
   {
      if(s_is_disconnected)
      {
         PrintFormat("[Test] ... CONNECTION RESTORED ... (Simulated at %s)", TimeToString(TimeCurrent()));
         s_is_disconnected = false;
      }
   }
   
   // Normal Operation
   g_trader.handle_tick();
   
   return(rates_total);
}
//+------------------------------------------------------------------+
