//+------------------------------------------------------------------+
//|                                     TestSameTF_DifferentCount.mq5 |
//|                             Copyright 2024, NautilusTrader Users |
//|                                      https://nautilustrader.io/ |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, NautilusTrader Users"
#property link      "https://nautilustrader.io/"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

// Correct includes
#include <Nautilus/core.mqh>
#include <Nautilus/Trader_Backfill.mqh>
#include <Nautilus/DataClient.mqh>  // Include DataClient

//--- global variables
Trader *g_trader = NULL;
DataClient *g_data_client = NULL;   // DataClient instance

//+------------------------------------------------------------------+
//| Test Actor Class                                                 |
//+------------------------------------------------------------------+
class TestActor : public Actor {
protected:
    int m_request_limit;
    int m_received_bars;
    string m_name;
    
public:
    TestActor(string name, int limit) : Actor(name, PERIOD_CURRENT), m_name(name), m_request_limit(limit), m_received_bars(0) {}
    
    virtual void on_start() override {
        PrintFormat("[%s] Starting...", m_name);
        
        // Request historical bars
        BarType bt(_Symbol, (ENUM_TIMEFRAMES)_Period);
        PrintFormat("[%s] Requesting %d bars for %s %s", 
            m_name, m_request_limit, bt.symbol, EnumToString((ENUM_TIMEFRAMES)bt.timeframe));
            
        request_bars(bt, m_request_limit);
        PrintFormat("[%s] Request sent", m_name);
    }
    
    virtual void on_bar(const Bar &bar) override {
        // Redundant with on_historical_data for this test
    }

    virtual void on_historical_data(const Bar &bar, string sender_id) override {
        m_received_bars++;
        
         // Always log for small counts
        PrintFormat("[%s] HISTORICAL: time=%s close=%.5f (count=%d) sender=%s", 
            m_name, TimeToString(bar.ts_event/1000000000), bar.close, m_received_bars, sender_id);
        
        if (m_received_bars > m_request_limit) { 
            PrintFormat("[%s] WARNING: DUPLICATE/EXTRA DATA DETECTED! Requested=%d, Received=%d", 
                m_name, m_request_limit, m_received_bars);
        }
    }
};

//+------------------------------------------------------------------+
//| Custom Indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit() {
    // Initialize Nautilus components
    g_trader = new Trader();
    g_data_client = new DataClient(); // Instantiate DataClient to handle requests
    
    // Create two actors with distinct small bar counts
    // ActorA requests 2 bars
    // ActorB requests 5 bars
    TestActor *actor1 = new TestActor("Actor_2Bars", 2);
    TestActor *actor2 = new TestActor("Actor_5Bars", 5);
    
    g_trader.add_actor(actor1);
    g_trader.add_actor(actor2);
    
    // Run the trader
    g_trader.start();
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom Indicator iteration function                              |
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
                const int &spread[]) {
    
    // Pump retries or messages if DataClient needs it (it subscribes to ticks)
    // But since request_bars is immediate, it should have run in OnInit -> Start -> Request -> DataClient -> Publish -> Actor
    
    return(rates_total);
}

//+------------------------------------------------------------------+
//| Custom Indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason) {
    if (g_trader != NULL) {
        delete g_trader;
        g_trader = NULL;
    }
    if (g_data_client != NULL) {
        delete g_data_client;
        g_data_client = NULL;
    }
}
