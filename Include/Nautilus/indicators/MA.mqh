//+------------------------------------------------------------------+
//|                                                           MA.mqh |
//|                                  Copyright 2025, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, MetaQuotes Ltd."
#property link      "https://www.mql5.com"

#include <nautilus/indicators/SMA.mqh>
#include <nautilus/indicators/EMA.mqh>
// --- MA Enum & Wrapper Class ---

enum ENUM_MA_TYPE {
    MA_SMA = 0,
    MA_EMA = 1
};

class CMA : public CIndicator {
private:
    CIndicator   *m_ma;
    ENUM_MA_TYPE  m_type;
    int           m_period;

public:
    CMA(ENUM_MA_TYPE type, int period) : m_type(type), m_period(period) {
        if(type == MA_SMA) m_ma = new CSMA(period);
        else m_ma = new CEMA(period);
    }
    ~CMA() { delete m_ma; }
    
    virtual void     handle_bar(const Bar &bar) override { m_ma.handle_bar(bar); }
    virtual void     handle_tick(const MqlTick &tick) override { m_ma.handle_tick(tick); }
    virtual void     reset() override { m_ma.reset(); }
    virtual double   value() const override { return m_ma.value(); }
    virtual bool     has_inputs() const override { return m_ma.has_inputs(); }
    virtual bool     initialized() const override { return m_ma.initialized(); }
    virtual string   name() const override { return m_ma.name(); }
};

