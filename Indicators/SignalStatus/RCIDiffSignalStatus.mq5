//+------------------------------------------------------------------+
//|                                    RCIDiffSignalStatus.mq5       |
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
#include <nautilus/indicators/RCIRealtime.mqh>
#include <MQLBasic\Visualization\StatusPainter.mqh>

// --- Signal Class ---

class CRCIDiffSignal : public CSignal {
private:
    CRCIRealtime *m_rci_short;
    CRCIRealtime *m_rci_long;
    double m_threshold;
    
public:
    CRCIDiffSignal(int period_short, int period_long, double threshold = 20.0) : m_threshold(threshold) {
        m_rci_short = new CRCIRealtime(period_short);
        m_rci_long = new CRCIRealtime(period_long);
        add_dependency(m_rci_short);
        add_dependency(m_rci_long);
    }
    
    virtual bool isUpSignal(const Bar &bar) override {
        if(!m_rci_short.initialized() || !m_rci_long.initialized()) return false;
        double diff = m_rci_short.value() - m_rci_long.value();
        return diff > m_threshold;
    }
    
    virtual bool isDownSignal(const Bar &bar) override {
        if(!m_rci_short.initialized() || !m_rci_long.initialized()) return false;
        double diff = m_rci_short.value() - m_rci_long.value();
        return diff < -m_threshold;
    }
    
    virtual string name() const override { return "RCIDiff"; }
    virtual bool has_inputs() const override { return true; }
    virtual bool initialized() const override { return m_rci_short.initialized() && m_rci_long.initialized(); }
};

// --- Actor Class ---

class CRCIDiffActor : public Actor {
private:
    CRCIDiffSignal *m_sig;
    CStatusPainter *m_painter;

public:
    CRCIDiffActor(CStatusPainter *painter) : Actor("RCIDiffActor"), m_painter(painter) {
        m_sig = new CRCIDiffSignal(13, 26, 100); // 差分が20以上になったらシグナル
    }
    ~CRCIDiffActor() { delete m_sig; }
    
    virtual void on_start() override {
        BarType bt(_Symbol, PERIOD_M1);
        register_indicator_for_bars(bt, m_sig);
        subscribe_bars(_Symbol, PERIOD_M1);
        subscribe_bundle_complete(_Symbol);
    }
    
    virtual void on_bundle_complete(datetime time, bool historical) override {
        if(m_painter == NULL) return;
        
        int sig_val = (int)m_sig.value();
        color col = (sig_val == 1) ? clrLimeGreen : (sig_val == -1 ? clrOrangeRed : clrGray);
        m_painter.Draw(0, time, col);
    }

    // 不要なのでon_bar削除 (addindicatorMTFにより自動)
    virtual void on_bar(const Bar &bar) override {}
    virtual void on_historical_data(const Bar &bar, string sender_id = "") override {}
};

// --- Global Indicator Variables ---

CMTFBundleProvider  *g_bp   = NULL;
CMTFBundlePublisher *g_pub  = NULL;
CRCIDiffActor       *g_actor = NULL;
CStatusPainter      *g_painter = NULL;

int OnInit() {
    g_painter = new CStatusPainter("RCI-DIFF", 1, -1, true);
    ENUM_TIMEFRAMES tfs[] = {PERIOD_M1};
    g_bp  = new CMTFBundleProvider("MQLBasic\\CustomBarSync\\ProviderBar", false, tfs, 50000);
    g_pub = new CMTFBundlePublisher(g_bp);
    g_actor = new CRCIDiffActor(g_painter);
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
