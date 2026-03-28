//+------------------------------------------------------------------+
//|                                    MAOrderSignalStatus.mq5       |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property indicator_separate_window
#property indicator_minimum 0
#property indicator_maximum 1

#include <nautilus/core.mqh>
#include <nautilus/MTFTypes.mqh>
#include <nautilus/MTFBundlePublisher.mqh>
#include <nautilus/Signal.mqh>
#include <nautilus/indicators/SMA.mqh>
#include <MQLBasic\Visualization\StatusPainter.mqh>

// --- Signal Class ---

class CMAOrderSignal : public CSignal {
private:
    CArrayObj m_mas;
    datetime  m_cross_time;
    int       m_prev_status; // 1 (Up), -1 (Down), 0 (None)

public:
    CMAOrderSignal(const int &periods[]) : m_cross_time(0), m_prev_status(0) {
        m_mas.FreeMode(true);
        for(int i=0; i<ArraySize(periods); i++) {
            CSMA *ma = new CSMA(periods[i]);
            m_mas.Add(ma);
            add_dependency(ma);
        }
    }
    
    virtual void on_bar(const Bar &bar) override {
        int current = 0;
        bool up = true;
        bool down = true;
        
        for(int i=0; i<m_mas.Total()-1; i++) {
            CSMA *ma1 = (CSMA*)m_mas.At(i);
            CSMA *ma2 = (CSMA*)m_mas.At(i+1);
            if(ma1.value() <= ma2.value()) up = false;
            // Short MA >= Long MA  (should mean down is false if we want strict perfect order for down)
            if(ma1.value() >= ma2.value()) down = false;
        }
        
        if(up) current = 1;
        else if(down) current = -1;
        
        if(current != 0 && current == m_prev_status) {
            // Keep cross time
        } else if(current != 0) {
            m_cross_time = bar.ts_event;
        } else {
            m_cross_time = 0;
        }
        m_prev_status = current;
    }
    
    virtual bool isUpSignal(const Bar &bar) override { return m_prev_status == 1; }
    virtual bool isDownSignal(const Bar &bar) override { return m_prev_status == -1; }
    
    datetime cross_time() const { return m_cross_time; }
    virtual string name() const override { return "MAOrder"; }
    virtual bool has_inputs() const override { return m_mas.Total() > 0; }
    virtual bool initialized() const override { 
        for(int i=0; i<m_mas.Total(); i++) if(!((CIndicator*)m_mas.At(i)).initialized()) return false;
        return true;
    }
};

// --- Actor Class ---

class CMAOrderActor : public Actor {
private:
    CMAOrderSignal *m_sig;
    CStatusPainter *m_painter;

public:
    CMAOrderActor(CStatusPainter *painter) : Actor("MAOrderActor"), m_painter(painter) {
        int ma_periods[] = {50, 100}; // 動的に変更可能
        m_sig = new CMAOrderSignal(ma_periods);
    }
    ~CMAOrderActor() { delete m_sig; }
    
    virtual void on_start() override {
        BarType bt(_Symbol, PERIOD_M1);
        register_indicator_for_bars(bt, m_sig);
        subscribe_bars(_Symbol, PERIOD_M1);
        subscribe_bundle_complete(_Symbol);
    }
    
    virtual void on_bundle_complete(datetime time, bool historical) override {
        if(m_painter == NULL) return;
        
        int sig_val = (int)m_sig.value();
        color col = (sig_val == 1) ? clrSteelBlue : (sig_val == -1 ? clrCrimson : clrGray);
        m_painter.Draw(0, time, col);
    }

    // 不要なのでon_bar削除 (addindicatorMTFにより自動)
    virtual void on_bar(const Bar &bar) override {}
    virtual void on_historical_data(const Bar &bar, string sender_id = "") override {}
};

// --- Global Indicator Variables ---

CMTFBundleProvider  *g_bp   = NULL;
CMTFBundlePublisher *g_pub  = NULL;
CMAOrderActor       *g_actor = NULL;
CStatusPainter      *g_painter = NULL;

int OnInit() {
    g_painter = new CStatusPainter("MA-ORDER", 1, -1, true);
    ENUM_TIMEFRAMES tfs[] = {PERIOD_M1};
    g_bp  = new CMTFBundleProvider("MQLBasic\\CustomBarSync\\ProviderBar", false, tfs, 5000);
    g_pub = new CMTFBundlePublisher(g_bp);
    g_actor = new CMAOrderActor(g_painter);
    g_actor.on_start();
    return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason) {
    if(g_bp    != NULL) { delete g_bp;    g_bp    = NULL; }
    if(g_pub   != NULL) { delete g_pub;   g_pub   = NULL; }
    if(g_actor != NULL) { delete g_actor; g_actor = NULL; }
    if(g_painter != NULL) { delete g_painter; g_painter = NULL; }
    MessageBus::ReleaseInstance();
}

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[]) {
    if(g_pub != NULL) g_pub.Update();
    return(rates_total);
}
