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

    virtual bool is_MTF() const override { return true; }

    /**
     * @brief 個別のバーによる更新（Actorシステムなどからの呼び出し用）
     */
    virtual void handle_bar(const Bar &bar) override {
        bool updated = false;
        for(int i = 0; i < m_mtf_dependencies.Total(); i++) {
            CMTFDependency *dep = (CMTFDependency*)m_mtf_dependencies.At(i);
            if(dep.timeframe == (ENUM_TIMEFRAMES)bar.bar_type.timeframe) {
                dep.indicator.handle_bar(bar);
                updated = true;
            }
        }
        
        if(updated) {
            // シグナルの再計算（引数NULLを許容する設計とする）
            m_signal = 0;
            if(isUpSignalMTF(NULL)) {
                m_signal = 1;
            } else if(isDownSignalMTF(NULL)) {
                m_signal = -1;
            }
        }
    }

    /**
     * @brief インジケータとそれが計算するべきTFをペアで追加する
     */
    void add_dependency(CIndicator *ind, ENUM_TIMEFRAMES tf) {
        if(ind == NULL) return;
        m_mtf_dependencies.Add(new CMTFDependency(ind, tf));
    }

    virtual void handle_bar_mtf(CMTFBarBundle *bdl) {
        if(bdl == NULL) return;
        
        // 1. 各依存インジケータに対して、該当TFのバ－を取り出して更新
        for(int i = 0; i < m_mtf_dependencies.Total(); i++) {
            CMTFDependency *dep = (CMTFDependency*)m_mtf_dependencies.At(i);
            switch(dep.timeframe) {
                case PERIOD_M1:  if(bdl.has_m1)  dep.indicator.handle_bar(bdl.m1); break;
                case PERIOD_M5:  if(bdl.has_m5)  dep.indicator.handle_bar(bdl.m5); break;
                case PERIOD_M15: if(bdl.has_m15) dep.indicator.handle_bar(bdl.m15); break;
                case PERIOD_H1:  if(bdl.has_h1)  dep.indicator.handle_bar(bdl.h1); break;
                case PERIOD_H4:  if(bdl.has_h4)  dep.indicator.handle_bar(bdl.h4); break;
            }
        }
        
        // 2. MTF用OnBarフック
        on_bar_mtf(bdl);

        // 3. シグナル判定
        m_signal = 0;
        if(isUpSignalMTF(bdl)) {
            m_signal = 1;
        } else if(isDownSignalMTF(bdl)) {
            m_signal = -1;
        }
    }

    // --- オーバーライド用仮想関数 ---
    virtual void on_bar_mtf(CMTFBarBundle *bdl) {}
    virtual bool isUpSignalMTF(CMTFBarBundle *bdl) { return false; }
    virtual bool isDownSignalMTF(CMTFBarBundle *bdl) { return false; }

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

    virtual bool isUpSignalMTF(CMTFBarBundle *bdl) override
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

    virtual bool isDownSignalMTF(CMTFBarBundle *bdl) override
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
