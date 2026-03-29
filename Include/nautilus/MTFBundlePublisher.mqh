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
        
        datetime prev_sync_time = m_bp.LastSyncTime(); // Update前の時刻を保持
        
        if(!m_bp.Update()) return;
      
        
        CMTFSynchronizer* sync = m_bp.Sync();
        if(sync != NULL) {
            datetime last_synced = m_bp.LastSyncTime();
            
            for(int i=0; i<sync.GetTFCount(); i++) {
                ENUM_TIMEFRAMES tf = sync.GetTF(i);
                CMTFDataFetcher* f = sync.GetFetcher(tf);
                if(f == NULL) continue;
                
                int count = f.AddedCount();
                int total = f.Total();
                for(int j = total - count; j < total; j++) {
                    CBar* b = f.At(j);
                    if(b == NULL) continue;
                    
                    datetime bar_end_time = (datetime)b.data.ts_event + PeriodSeconds(tf);
                    
                    // 同期済み時刻以前のBarが後から届いた場合（境界を含む）
                    if(bar_end_time <= prev_sync_time) {
                        Print(StringFormat("[BundlePublisher] Delayed Bar Found & Corrected: %s, TF: %s, BarTime: %s", 
                                          m_symbol, EnumToString(tf), TimeToString((datetime)b.data.ts_event)));
                        
                        // 1. 該当TFのバーを配信（Actor内のインジケータ値を更新）
                        _publish(tf, b.data, true); 
                        
                        // 2. その時刻のBundleCompleteを再発行し、描画を促す
                        MessageBus::GetInstance().publish(TopicBundleComplete(m_symbol), NULL, (double)bar_end_time, "BundlePublisher", true);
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
            
            // 依存関係を先に更新するため、上位足から下位足の順にPublish
            for(int j = sync.GetTFCount() - 1; j >= 0; j--) {
                ENUM_TIMEFRAMES tf = sync.GetTF(j);
                if(sync.GetBundleHas(bdl, tf)) {
                    Bar bar;
                    sync.GetBundleBar(bdl, tf, bar);
                    _publish(tf, bar, is_historical);
                }
            }
            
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
