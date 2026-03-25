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
        
        if(!m_bp.Update()) return;
      
        
        // --- [ADD] 遅延配信Barの単発補填セクション ---
        CMTFSynchronizer* sync = m_bp.Sync();
        if(sync != NULL) {
            ENUM_TIMEFRAMES tfs[] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4, PERIOD_D1};
            datetime last_synced = m_bp.LastSyncTime();
            
            for(int i=0; i<ArraySize(tfs); i++) {
                CMTFDataFetcher* f = sync.GetFetcher(tfs[i]);
                if(f == NULL) continue;
                
                int count = f.AddedCount();
                int total = f.Total();
                for(int j = total - count; j < total; j++) {
                    CBar* b = f.At(j);
                    if(b == NULL) continue;
                    // 同期済み時刻（1分足Bundleの最新）よりも、Barの終了時刻（開始時刻 + Timeframe分）が過去であれば遅延とみなす
                    if((datetime)b.data.ts_event + PeriodSeconds(tfs[i]) <= last_synced) {
                        Alert(StringFormat("[BundlePublisher] Delayed Bar Found: %s, TF: %s, BarTime: %s, AlreadySyncedUntil: %s", 
                                          m_symbol, EnumToString(tfs[i]), TimeToString((datetime)b.data.ts_event), TimeToString(last_synced)));
                        _publish(tfs[i], b.data, true); 
                    }
                }
            }
        }
        // ------------------------------------------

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
