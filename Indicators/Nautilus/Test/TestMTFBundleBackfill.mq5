//+------------------------------------------------------------------+
//|                                     TestMTFBundleBackfill.mq5    |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

#include <Nautilus/core.mqh>
#include <Nautilus/MTFTypes.mqh>
#include <Nautilus/MTFBundlePublisher.mqh>

input bool InpIncludeLatest = false;

// Global Instances
CMTFSynchronizer    *g_sync   = NULL;
CMTFBundleProvider  *g_bp     = NULL;
CMTFBundlePublisher *g_pub    = NULL;

// --- Test Actor to verify interleaved bar delivery ---
class BundleTestActor : public Actor
{
public:
    BundleTestActor() : Actor("BundleTestActor") {}
    
    virtual void on_start() override
    {
        // 動作検証のため、M1 と M5 を購読
        subscribe_bars(_Symbol, PERIOD_M1);
        subscribe_bars(_Symbol, PERIOD_M5);
        Print("[TestActor] Subscribed to PERIOD_M1 and PERIOD_M5");
    }

    virtual void handle_bar(const Bar &bar, bool historical, string sender_id = "") override
    {
        // バーの受信順序が時系列（M1とM5が入り交じる）であることを確認
        datetime t_bar = (datetime)bar.ts_event;
        ENUM_TIMEFRAMES tf = (ENUM_TIMEFRAMES)bar.bar_type.timeframe;
        
        PrintFormat("[Actor] RECV: %s bar at %s (Hist: %s, From: %s)", 
                    EnumToString(tf),
                    TimeToString(t_bar), 
                    historical ? "YES" : "NO",
                    sender_id);
    }
    
    virtual void on_bar(const Bar &bar) override {}
};

BundleTestActor *g_actor = NULL;

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit()
{
    Print("--- Starting MTF Bundle Synchronized Delivery Test ---");
    
    // 同期プロバイダ一式の生成
    g_sync = new CMTFSynchronizer("MQLBasic\\CustomBarSync\\ProviderBar", InpIncludeLatest);
    g_bp   = new CMTFBundleProvider(g_sync);
    g_pub  = new CMTFBundlePublisher(g_bp);
    
    // Actorの生成と購読開始
    g_actor = new BundleTestActor();
    g_actor.on_start();
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator deinitialization function                       |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(g_sync != NULL)  { delete g_sync; g_sync = NULL; }
    if(g_bp != NULL)    { delete g_bp;   g_bp   = NULL; }
    if(g_pub != NULL)   { delete g_pub;  g_pub  = NULL; }
    if(g_actor != NULL) { delete g_actor; g_actor = NULL; }
    
    MessageBus::ReleaseInstance();
    Print("--- MTF Bundle Test Finished ---");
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
    if(g_pub == NULL) return 0;
    
    // 初回の更新でバックフィル（過去バー）が一気に配信される
    if(!g_sync.UpdateAll()) return 0;
    g_pub.Update();
    
    return(rates_total);
}
//+------------------------------------------------------------------+
