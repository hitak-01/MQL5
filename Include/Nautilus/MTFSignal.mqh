//+------------------------------------------------------------------+
//|                                                    MTFSignal.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_MTFSIGNAL_MQH
#define NAUTILUS_MTFSIGNAL_MQH

#include <Nautilus/Signal.mqh>
#include <Nautilus/MTFTypes.mqh>

//+------------------------------------------------------------------+
//| タイムフレームとインジケータをペアで管理するラッパークラス       |
//+------------------------------------------------------------------+
class CMTFDependency : public CObject {
public:
    CIndicator*      indicator;
    ENUM_TIMEFRAMES  timeframe;

    CMTFDependency(CIndicator* ind, ENUM_TIMEFRAMES tf) 
        : indicator(ind), timeframe(tf) {}
    ~CMTFDependency() {
        if(indicator != NULL) delete indicator;
    }
};

//+------------------------------------------------------------------+
//| MTFデータを処理するSignal拡張クラス                              |
//+------------------------------------------------------------------+
class CMTFSignal : public CSignal {
protected:
    CArrayObj m_mtf_dependencies;

public:
    CMTFSignal() { 
        m_mtf_dependencies.FreeMode(true); 
    }
    
    virtual ~CMTFSignal() { 
        m_mtf_dependencies.Clear(); 
    }

    /**
     * @brief インジケータとそれが計算するべきTFをペアで追加する
     */
    void add_dependency(CIndicator *ind, ENUM_TIMEFRAMES tf) {
        if(ind == NULL) return;
        m_mtf_dependencies.Add(new CMTFDependency(ind, tf));
    }

    /**
     * @brief Bundleを受け取り、依存インジケータをそれぞれ該当するTFのBarで更新する
     */
    virtual void handle_bar_mtf(CMTFBarBundle *bundle) {
        if(bundle == NULL) return;
        
        // 1. 各依存インジケータに対して、該当TFのバ－を取り出して更新
        for(int i = 0; i < m_mtf_dependencies.Total(); i++) {
            CMTFDependency *dep = (CMTFDependency*)m_mtf_dependencies.At(i);
            CBar* target_bar = GetBarFromBundle(bundle, dep.timeframe);
            if(target_bar != NULL) {
                dep.indicator.handle_bar(target_bar.data);
            }
        }
        
        // 2. MTF用OnBarフック
        on_bar_mtf(bundle);

        // 3. シグナル判定
        m_signal = 0;
        if(isUpSignalMTF(bundle)) {
            m_signal = 1;
        } else if(isDownSignalMTF(bundle)) {
            m_signal = -1;
        }
    }

    // --- オーバーライド用仮想関数 ---
    virtual void on_bar_mtf(CMTFBarBundle *bundle) {}
    virtual bool isUpSignalMTF(CMTFBarBundle *bundle) { return false; }
    virtual bool isDownSignalMTF(CMTFBarBundle *bundle) { return false; }

    // CSignalの純粋仮想関数等の実装
    virtual bool has_inputs() const override {
        if(m_mtf_dependencies.Total() == 0) return false;
        for(int i = 0; i < m_mtf_dependencies.Total(); i++) {
            CMTFDependency *dep = (CMTFDependency*)m_mtf_dependencies.At(i);
            if(!dep.indicator.has_inputs()) return false;
        }
        return true;
    }

    virtual bool initialized() const override {
        if(m_mtf_dependencies.Total() == 0) return false;
        for(int i = 0; i < m_mtf_dependencies.Total(); i++) {
            CMTFDependency *dep = (CMTFDependency*)m_mtf_dependencies.At(i);
            if(!dep.indicator.initialized()) return false;
        }
        return true;
    }

private:
    CBar* GetBarFromBundle(CMTFBarBundle* bundle, ENUM_TIMEFRAMES tf) {
        switch(tf) {
            case PERIOD_M1:  return bundle.m1;
            case PERIOD_M5:  return bundle.m5;
            case PERIOD_M15: return bundle.m15;
            case PERIOD_H1:  return bundle.h1;
            case PERIOD_H4:  return bundle.h4;
            default: return NULL; // TODO: 必要に応じて全TFをサポート
        }
    }
};

//+------------------------------------------------------------------+
//| 判定条件を保持するルールクラス                                   |
//+------------------------------------------------------------------+
class CMTFSignalCondition : public CObject
{
public:
    CIndicator*      indicator;
    ENUM_TIMEFRAMES  timeframe;
    int              expected;   // Target value for 'Up' direction or Filter match
    bool             is_filter;
   
    CMTFSignalCondition(CIndicator* ind, ENUM_TIMEFRAMES tf, int exp, bool flt) 
        : indicator(ind), timeframe(tf), expected(exp), is_filter(flt) {}
};

//+------------------------------------------------------------------+
//| 複数のMTFインジケータを組み合わせてシグナルを判定するクラス      |
//+------------------------------------------------------------------+
class CCombinedMTFSignal : public CMTFSignal
{
protected:
    CArrayObj m_conditions;

public:
    CCombinedMTFSignal() { m_conditions.FreeMode(true); }
    virtual ~CCombinedMTFSignal() { m_conditions.Clear(); }

    /**
     * @brief フィルター信号の追加。方向に関わらず指定した値であることが期待される。
     */
    void addFilterSignal(CIndicator *ind, ENUM_TIMEFRAMES tf, int expected)
    {
        add_dependency(ind, tf);
        m_conditions.Add(new CMTFSignalCondition(ind, tf, expected, true));
    }

    /**
     * @brief 対称性信号の追加。Upのときに期待する値を指定し、Downでは反転して評価される。
     */
    void addSymmetrySignal(CIndicator *ind, ENUM_TIMEFRAMES tf, int expected = 1)
    {
        add_dependency(ind, tf);
        m_conditions.Add(new CMTFSignalCondition(ind, tf, expected, false));
    }

    virtual bool isUpSignalMTF(CMTFBarBundle *bundle) override
    {
        if(m_conditions.Total() == 0) return false;
        bool has_symmetry = false;

        for(int i = 0; i < m_conditions.Total(); i++)
        {
            CMTFSignalCondition *c = (CMTFSignalCondition*)m_conditions.At(i);
            if(c.is_filter) {
                if((int)c.indicator.value() != c.expected) return false;
            } else {
                has_symmetry = true;
                if((int)c.indicator.value() != c.expected) return false;
            }
        }
        return has_symmetry;
    }

    virtual bool isDownSignalMTF(CMTFBarBundle *bundle) override
    {
        if(m_conditions.Total() == 0) return false;
        bool has_symmetry = false;

        for(int i = 0; i < m_conditions.Total(); i++)
        {
            CMTFSignalCondition *c = (CMTFSignalCondition*)m_conditions.At(i);
            if(c.is_filter) {
                if((int)c.indicator.value() != c.expected) return false;
            } else {
                has_symmetry = true;
                if((int)c.indicator.value() != -c.expected) return false;
            }
        }
        return has_symmetry;
    }
};

#endif // NAUTILUS_MTFSIGNAL_MQH
