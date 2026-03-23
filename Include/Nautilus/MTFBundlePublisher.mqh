//+------------------------------------------------------------------+
//|                                       MTFBundlePublisher.mqh     |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_MTF_BUNDLE_PUBLISHER_MQH
#define NAUTILUS_MTF_BUNDLE_PUBLISHER_MQH

#include <Nautilus/core.mqh>
#include <Nautilus/MTFTypes.mqh>

/**
 * CMTFBundlePublisher
 * CMTFBundleProviderを所有し、生成されたBundle内のバーをMessageBusへ配信するクラス。
 * M1, M5, M15, H1, H4 の各時間軸が確定したタイミングで順次メッセージを飛ばします。
 */
class CMTFBundlePublisher
{
private:
    CMTFBundleProvider* m_bp;
    int                 m_last_index;
    string              m_symbol;

public:
    CMTFBundlePublisher(CMTFBundleProvider* bp) 
        : m_bp(bp), m_symbol(_Symbol), m_last_index(0) {}
    
    ~CMTFBundlePublisher() {}

    /**
     * @brief 内部Providerを更新し、新規Bundle内のバーをPublishする。
     */
    void Update()
    {
        if(m_bp == NULL) return;
        
        m_bp.Update();
        int total = m_bp.Total();
        
        for(int i = m_last_index; i < total; i++)
        {
            CMTFBarBundle* bdl = m_bp.At(i);
            if(bdl == NULL) continue;
            
            // ルループ内の最後以外のインデックスは過去データとみなす (シンプルな判定)
            // ※より厳密なリアルタイム判定が必要な場合はエンジン側の状態を参照
            bool is_historical = (i < total - 1);
            
            // 時系列順に流すため、下位足から上位足の順にPublish
            if(bdl.has_m1)  _publish(PERIOD_M1,  bdl.m1,  is_historical);
            if(bdl.has_m5)  _publish(PERIOD_M5,  bdl.m5,  is_historical);
            if(bdl.has_m15) _publish(PERIOD_M15, bdl.m15, is_historical);
            if(bdl.has_h1)  _publish(PERIOD_H1,  bdl.h1,  is_historical);
            if(bdl.has_h4)  _publish(PERIOD_H4,  bdl.h4,  is_historical);
            if(bdl.has_d1)  _publish(PERIOD_D1,  bdl.d1,  is_historical); // 追加
            
            // 各Bundleの全時間軸を配信したあとに通知を発行
            MessageBus::GetInstance().publish(TopicBundleComplete(m_symbol), NULL, (double)bdl.time, "BundlePublisher", is_historical);
        }
        
        m_last_index = total;
    }

private:
    void _publish(ENUM_TIMEFRAMES tf, const Bar &b, bool historical)
    {
        string topic = TopicBars(m_symbol, tf);
        MessageBus::GetInstance().publish(topic, new CBar(b), 0, "BundlePublisher", historical);
    }
};

#endif // NAUTILUS_MTF_BUNDLE_PUBLISHER_MQH
