//+------------------------------------------------------------------+
//|                                                     MTFTypes.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_MTFTYPES_MQH
#define NAUTILUS_MTFTYPES_MQH

#include <nautilus/core.mqh>
#include <Arrays\ArrayInt.mqh>

struct STFSelection {
    bool use_m1;
    bool use_m5;
    bool use_m15;
    bool use_h1;
    bool use_h4;
    bool use_d1;
    
    STFSelection() {
        use_m1  = true;
        use_m5  = true;
        use_m15 = true;
        use_h1  = true;
        use_h4  = true;
        use_d1  = true;
    }
};

class CMTFBarBundle : public CObject {
public:
    datetime time;
    Bar m1;
    Bar m5;
    Bar m15;
    Bar h1;
    Bar h4;
    Bar d1; // 追加

    bool has_m1;
    bool has_m5;
    bool has_m15;
    bool has_h1;
    bool has_h4;
    bool has_d1; // 追加

    CMTFBarBundle(datetime t) : time(t) {
        has_m1 = has_m5 = has_m15 = has_h1 = has_h4 = has_d1 = false;
    }
    ~CMTFBarBundle() {}
};

#define bundle CMTFBarBundle

class CMTFDataFetcher : public CObject {
private:
    int m_handle;
    ENUM_TIMEFRAMES m_tf;
    string m_symbol;
    CArrayObj m_bars; 
    int m_prev_bars;
    bool m_include_latest;
    int m_added_count; // 今回のUpdateで追加されたBarの数

public:
    CMTFDataFetcher(string sym, ENUM_TIMEFRAMES tf, string provider_path, bool include_latest = false) {
        m_symbol = sym; m_tf = tf; m_include_latest = include_latest;
        m_handle = iCustom(m_symbol, m_tf, provider_path);
        if(m_handle == INVALID_HANDLE) {
            PrintFormat("ERROR: Failed to create handle for %s, TF: %s, Error: %d", m_symbol, EnumToString(m_tf), GetLastError());
        } else {
            PrintFormat("SUCCESS: Valid handle %d created for TF: %s", m_handle, EnumToString(m_tf));
        }
        m_bars.FreeMode(true); 
        m_prev_bars = 0;
        m_added_count = 0;
    }
    ~CMTFDataFetcher() { 
        m_bars.Clear();
        if(m_handle != INVALID_HANDLE) IndicatorRelease(m_handle); 
    }
    
    bool Update() {
        m_added_count = 0; // 開始時にリセット
        if(m_handle == INVALID_HANDLE) return false;
        int calculated = BarsCalculated(m_handle);
        if(calculated <= 0) return false;

        int effective_calc = m_include_latest ? calculated : (calculated - 1);
        if(effective_calc <= 0) return false;

        int to_copy = 1;
        if(m_prev_bars == 0 || m_bars.Total() == 0) {
            to_copy = effective_calc;
            m_bars.Clear();
        } else {
            to_copy = effective_calc - m_prev_bars;
            if(to_copy < 0) {
                m_bars.Clear();
                to_copy = effective_calc;
            } else {
                to_copy += 1; 
            }
        }

        int start_pos = m_include_latest ? 0 : 1;

        double o[], h[], l[], c[], t[], v[];
        int copied_t = CopyBuffer(m_handle, 4, start_pos, to_copy, t);
        if(copied_t <= 0) return false; 
        
        if(CopyBuffer(m_handle, 0, start_pos, to_copy, o) <= 0) return false;
        if(CopyBuffer(m_handle, 1, start_pos, to_copy, h) <= 0) return false;
        if(CopyBuffer(m_handle, 2, start_pos, to_copy, l) <= 0) return false;
        if(CopyBuffer(m_handle, 3, start_pos, to_copy, c) <= 0) return false;
        if(CopyBuffer(m_handle, 5, start_pos, to_copy, v) <= 0) return false;
        
        for(int i = 0; i < copied_t; i++) {
            // ts_eventは開始時刻（Open Time）とする
            long ts = (long)t[i];
            
            bool added_or_updated = false;
            
            if(m_bars.Total() > 0) {
                CBar* last_bar = (CBar*)m_bars.At(m_bars.Total() - 1);
                
                // 最後尾のバーと同じ時刻なら上書き（更新）
                if(last_bar.data.ts_event == ts) {
                    last_bar.data.open = o[i]; 
                    last_bar.data.high = h[i]; 
                    last_bar.data.low = l[i]; 
                    last_bar.data.close = c[i];
                    last_bar.data.volume = v[i];
                    added_or_updated = true;
                }
                // 最後尾より新しい時刻なら追加
                else if(ts > last_bar.data.ts_event) {
                    added_or_updated = false;
                } else {
                    // それ以外の過去のデータ（通常ありえないが念のためスキップ）
                    added_or_updated = true; 
                }
            }
            
            // 初回または新しい時刻のデータの場合は追加
            if(!added_or_updated) {
                Bar raw_bar;
                raw_bar.bar_type = BarType(m_symbol, m_tf);
                raw_bar.open = o[i]; 
                raw_bar.high = h[i]; 
                raw_bar.low = l[i]; 
                raw_bar.close = c[i];
                raw_bar.volume = v[i];
                raw_bar.ts_event = ts;
                raw_bar.ts_init  = ts;
                m_bars.Add(new CBar(raw_bar)); 
                m_added_count++; // 追加をカウント
            }
        }
        
        m_prev_bars = effective_calc;
        return true;
    }

    CBar* GetBarByTime(datetime target_time) {
        long target_ns = (long)target_time;
        int total = m_bars.Total();
        if(total == 0) return NULL;
        
        int low = 0;
        int high = total - 1;
        
        while(low <= high) {
            int mid = low + (high - low) / 2;
            CBar* b = (CBar*)m_bars.At(mid);
            if(b.data.ts_event == target_ns) {
                return b;
            } else if(b.data.ts_event < target_ns) {
                low = mid + 1;
            } else {
                high = mid - 1;
            }
        }
        return NULL; 
    }

    /**
     * @brief 指定時刻のバーシフト（0=最新確定足）を返す。
     *        内部配列のバイナリサーチで計算し iBarShift を使わない。
     * @return  見つかった場合 >= 0 のシフト値、見つからなければ -1
     */
    int GetBarShift(datetime target_time) const {
        long target_ns = (long)target_time;
        int total = m_bars.Total();
        if(total == 0) return -1;

        int low = 0;
        int high = total - 1;

        while(low <= high) {
            int mid = low + (high - low) / 2;
            CBar* b = (CBar*)m_bars.At(mid);
            if(b.data.ts_event == target_ns) {
                int shift = total - 1 - mid;
                if(!m_include_latest) shift += 1; // 形成中バー(idx=0)分を補正
                return shift;
            }
            else if(b.data.ts_event < target_ns)
                low = mid + 1;
            else
                high = mid - 1;
        }
        return -1;
    }

    int Total() const { return m_bars.Total(); }
    CBar* At(int index) const { return (CBar*)m_bars.At(index); }
    int AddedCount() const { return m_added_count; }
    ENUM_TIMEFRAMES Timeframe() const { return m_tf; }
};

class CMTFSynchronizer {
private:
    CArrayObj m_fetchers;   // CMTFDataFetcher*
    CArrayInt m_tfs;        // ENUM_TIMEFRAMES を int で格納
    CMTFBarBundle* m_bundle;

public:
    // TFに応じたメンバ操作ヘルパ (MQL5ではメンバへのポインタ取得が制限されるため関数化)
    void SetBundleData(CMTFBarBundle* b, ENUM_TIMEFRAMES tf, const Bar &data, bool has) const {
        switch(tf) {
            case PERIOD_M1:  b.m1 = data; b.has_m1 = has; break;
            case PERIOD_M5:  b.m5 = data; b.has_m5 = has; break;
            case PERIOD_M15: b.m15 = data; b.has_m15 = has; break;
            case PERIOD_H1:  b.h1 = data; b.has_h1 = has; break;
            case PERIOD_H4:  b.h4 = data; b.has_h4 = has; break;
            case PERIOD_D1:  b.d1 = data; b.has_d1 = has; break;
        }
    }
    
    bool GetBundleHas(const CMTFBarBundle* b, ENUM_TIMEFRAMES tf) const {
        switch(tf) {
            case PERIOD_M1:  return b.has_m1;
            case PERIOD_M5:  return b.has_m5;
            case PERIOD_M15: return b.has_m15;
            case PERIOD_H1:  return b.has_h1;
            case PERIOD_H4:  return b.has_h4;
            case PERIOD_D1:  return b.has_d1;
        }
        return false;
    }

    // バーのコピーを返すヘルパ
    void GetBundleBar(const CMTFBarBundle* b, ENUM_TIMEFRAMES tf, Bar &out_bar) const {
        switch(tf) {
            case PERIOD_M1:  out_bar = b.m1;  break;
            case PERIOD_M5:  out_bar = b.m5;  break;
            case PERIOD_M15: out_bar = b.m15; break;
            case PERIOD_H1:  out_bar = b.h1;  break;
            case PERIOD_H4:  out_bar = b.h4;  break;
            case PERIOD_D1:  out_bar = b.d1;  break;
        }
    }

    ENUM_TIMEFRAMES GetTF(int index) const { return (ENUM_TIMEFRAMES)m_tfs.At(index); }
    int GetTFCount() const { return m_tfs.Total(); }

private:
    void InitFetchers(string provider_path, bool include_latest, const ENUM_TIMEFRAMES &tfs[]) {
        m_fetchers.Clear();
        m_tfs.Clear();
        for(int i=0; i<ArraySize(tfs); i++) {
            ENUM_TIMEFRAMES tf = tfs[i];
            m_tfs.Add((int)tf);
            m_fetchers.Add(new CMTFDataFetcher(_Symbol, tf, provider_path, include_latest));
        }
        m_bundle = new CMTFBarBundle(0);
    }

public:
    CMTFSynchronizer(string provider_path, bool include_latest, const ENUM_TIMEFRAMES &tfs[]) {
        m_fetchers.FreeMode(true);
        InitFetchers(provider_path, include_latest, tfs);
    }
    
    // 後方互換性用 (デフォルトTF設定)
    CMTFSynchronizer(string provider_path, bool include_latest = false) {
        m_fetchers.FreeMode(true);
        ENUM_TIMEFRAMES default_tfs[] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_H1, PERIOD_H4, PERIOD_D1};
        InitFetchers(provider_path, include_latest, default_tfs);
    }
    
    ~CMTFSynchronizer() {
        m_fetchers.Clear();
        delete m_bundle;
    }

    bool UpdateAll() {
        bool ok = true;
        for(int i=0; i<m_fetchers.Total(); i++) {
            CMTFDataFetcher* f = (CMTFDataFetcher*)m_fetchers.At(i);
            ok &= f.Update();
        }
        return ok;
    }

    CMTFBarBundle* SyncAtLevel(datetime arbitrary_time) {
        m_bundle.time = arbitrary_time;
        for(int i=0; i<m_fetchers.Total(); i++) {
            ENUM_TIMEFRAMES tf = (ENUM_TIMEFRAMES)m_tfs.At(i);
            CMTFDataFetcher* f = (CMTFDataFetcher*)m_fetchers.At(i);

            CBar* b = f.GetBarByTime(arbitrary_time - PeriodSeconds(tf));
            Bar data;
            bool has = (b != NULL);
            if(has) data = b.data;
            SetBundleData(m_bundle, tf, data, has);
        }
        return m_bundle;
    }

    int GetBarShift(ENUM_TIMEFRAMES tf, datetime target_time) const {
        for(int i=0; i<m_fetchers.Total(); i++) {
            if((ENUM_TIMEFRAMES)m_tfs.At(i) == tf) {
                CMTFDataFetcher* f = (CMTFDataFetcher*)m_fetchers.At(i);
                return f.GetBarShift(target_time);
            }
        }
        return -1;
    }

    CMTFDataFetcher* GetFetcher(ENUM_TIMEFRAMES tf) const {
        for(int i=0; i<m_fetchers.Total(); i++) {
            if((ENUM_TIMEFRAMES)m_tfs.At(i) == tf) {
                return (CMTFDataFetcher*)m_fetchers.At(i);
            }
        }
        return NULL;
    }

    ENUM_TIMEFRAMES GetSmallestTF() const {
        if(m_tfs.Total() == 0) return PERIOD_CURRENT;
        ENUM_TIMEFRAMES smallest = (ENUM_TIMEFRAMES)m_tfs.At(0);
        for(int i=1; i<m_tfs.Total(); i++) {
            ENUM_TIMEFRAMES tf = (ENUM_TIMEFRAMES)m_tfs.At(i);
            if(PeriodSeconds(tf) < PeriodSeconds(smallest)) smallest = tf;
        }
        return smallest;
    }

    datetime GetOldestTimeOfSmallestTF() const {
        ENUM_TIMEFRAMES tf = GetSmallestTF();
        CMTFDataFetcher* f = GetFetcher(tf);
        if(f != NULL && f.Total() > 0) return (datetime)f.At(0).data.ts_event;
        return 0;
    }

    datetime GetNewestTimeOfSmallestTF() const {
        ENUM_TIMEFRAMES tf = GetSmallestTF();
        CMTFDataFetcher* f = GetFetcher(tf);
        if(f != NULL && f.Total() > 0) return (datetime)f.At(f.Total() - 1).data.ts_event;
        return 0;
    }

    int GetTotalBarsCount() const {
        int total = 0;
        for(int i=0; i<m_fetchers.Total(); i++) {
            CMTFDataFetcher* f = (CMTFDataFetcher*)m_fetchers.At(i);
            total += f.Total();
        }
        return total;
    }

    bool IsSmallestTFMissingButUpperHit(const CMTFBarBundle* b) const {
        if(m_tfs.Total() == 0) return false;
        ENUM_TIMEFRAMES smallest = GetSmallestTF();
        if(!GetBundleHas(b, smallest)) {
            for(int i=0; i<m_tfs.Total(); i++) {
                ENUM_TIMEFRAMES tf = (ENUM_TIMEFRAMES)m_tfs.At(i);
                if(tf == smallest) continue;
                if(GetBundleHas(b, tf)) return true;
            }
        }
        return false;
    }
};
//+------------------------------------------------------------------+
//| Bundleを自動で生成・履歴管理するクラス                           |
//+------------------------------------------------------------------+
class CMTFBundleProvider
{
private:
    CMTFSynchronizer* m_sync;
    CArrayObj         m_bundles;
    datetime          m_last_sync_time;
    int               m_lookback_minutes;
    int               m_prev_total_bars; // 全TFのバー数増加検知用

public:
    CMTFBundleProvider(string provider_path, bool include_latest, const ENUM_TIMEFRAMES &tfs[], int lookback_mins = 0) 
        : m_lookback_minutes(lookback_mins), m_last_sync_time(0), m_prev_total_bars(0) {
        m_bundles.FreeMode(true);
        m_sync = new CMTFSynchronizer(provider_path, include_latest, tfs);
        
        string active_tfs = "Enabled TFs: ";
        for(int i=0; i<m_sync.GetTFCount(); i++) {
            active_tfs += EnumToString(m_sync.GetTF(i)) + " ";
        }
        Print(active_tfs);
    }
    
    // 後方互換性用
    CMTFBundleProvider(string provider_path, bool include_latest, const STFSelection &selection, int lookback_mins = 0) 
        : m_lookback_minutes(lookback_mins), m_last_sync_time(0), m_prev_total_bars(0) {
        m_bundles.FreeMode(true);
        ENUM_TIMEFRAMES tfs[];
        if(selection.use_m1)  { int s=ArraySize(tfs); ArrayResize(tfs, s+1); tfs[s]=PERIOD_M1; }
        if(selection.use_m5)  { int s=ArraySize(tfs); ArrayResize(tfs, s+1); tfs[s]=PERIOD_M5; }
        if(selection.use_m15) { int s=ArraySize(tfs); ArrayResize(tfs, s+1); tfs[s]=PERIOD_M15; }
        if(selection.use_h1)  { int s=ArraySize(tfs); ArrayResize(tfs, s+1); tfs[s]=PERIOD_H1; }
        if(selection.use_h4)  { int s=ArraySize(tfs); ArrayResize(tfs, s+1); tfs[s]=PERIOD_H4; }
        if(selection.use_d1)  { int s=ArraySize(tfs); ArrayResize(tfs, s+1); tfs[s]=PERIOD_D1; }
        m_sync = new CMTFSynchronizer(provider_path, include_latest, tfs);
        
        string active_tfs = "Enabled TFs (legacy): ";
        for(int i=0; i<m_sync.GetTFCount(); i++) active_tfs += EnumToString(m_sync.GetTF(i)) + " ";
        Print(active_tfs);
    }

    ~CMTFBundleProvider() {
        if(m_sync != NULL) {
            delete m_sync;
            m_sync = NULL;
        }
    }
    
    CMTFSynchronizer* Sync() const { return m_sync; }
    datetime LastSyncTime() const { return m_last_sync_time; }
    
    
    // 1分刻みの時間軸ベースでBundleを生成（欠損に強い設計）
    bool  Update() {
        // 1. まず全TFのデータを更新する
        if(!m_sync.UpdateAll()) return false;

        // 2. 有効な全TFのバー数合計が増加していなければスキップ
        int current_total_bars = m_sync.GetTotalBarsCount();
        if(current_total_bars <= m_prev_total_bars) return false;

        // 目標時刻（上限）の設定: 最小TFの最新バー時刻を取得
        //datetime current_min = m_sync.GetNewestTimeOfSmallestTF();
        datetime current_min = TimeCurrent();
        //Print(current_min,",",TimeCurrent());
        
        if(current_min == 0) return false; // バーが存在しなければスキップ
        current_min -= (current_min % 60);

        // 3. 開始時刻の決定
        datetime t_start;
        if(m_last_sync_time == 0) {
            datetime oldest_available = m_sync.GetOldestTimeOfSmallestTF();
            if(oldest_available == 0) return false; // バーが存在しないため開始時間を決定できない場合は一旦スキップする
            oldest_available -= (oldest_available % 60);

            if(m_lookback_minutes > 0) {
                t_start = current_min - (m_lookback_minutes * 60);
                if(t_start < oldest_available) {
                    t_start = oldest_available; // 取得可能な最古より昔を指定された場合は、取得可能な最古に制限
                }
            } else {
                t_start = oldest_available;
            }
        } else {
            // 続きから走査
            t_start = m_last_sync_time + 60;
        }

        // 4. 現在分まで1分づつインクリメントして同期
        for(datetime t = t_start; t <= current_min; t += 60) {
            CMTFBarBundle* src = m_sync.SyncAtLevel(t);
            
            // 何もヒットしない分はスキップ
            bool any_hit = false;
            for(int i = 0; i < m_sync.GetTFCount(); i++) {
                if(m_sync.GetBundleHas(src, m_sync.GetTF(i))) { any_hit = true; break; }
            }
            if(!any_hit) {
                m_last_sync_time = t;
                continue;
            }

            // 例外チェック: 最小TFがないのに上位足がある場合
            if(m_sync.IsSmallestTFMissingButUpperHit(src)) {
                Alert(StringFormat("Bundle EXCEPTION: Smallest TF missing but Upper TF hit at %s", TimeToString(t)));
            }

            // 有効なBundleとして保存
            CMTFBarBundle* target = new CMTFBarBundle(t);
            CopyBundle(target, src);
            m_bundles.Add(target);
            
            m_last_sync_time = t;
        }

        // 5. 処理済みの全TFバー数を記録
        m_prev_total_bars = current_total_bars;
        return true;
    }
    
    // datetimeベースの二部探索
    CMTFBarBundle* GetBundle(datetime t) {
        int low = 0;
        int high = m_bundles.Total() - 1;
        
        while(low <= high) {
            int mid = (low + high) / 2;
            CMTFBarBundle* b = (CMTFBarBundle*)m_bundles.At(mid);
            if(b.time == t) return b;
            if(b.time < t) low = mid + 1;
            else high = mid - 1;
        }
        return NULL;
    }

    int GetBarShift(ENUM_TIMEFRAMES tf, datetime t) const {
        if(m_sync != NULL) {
            return m_sync.GetBarShift(tf, t);
        }
        return -1;
    }

    int Total() const { return m_bundles.Total(); }
    CMTFBarBundle* At(int index) const { return (CMTFBarBundle*)m_bundles.At(index); }


private:
    void CopyBundle(CMTFBarBundle* dst, CMTFBarBundle* src) {
        dst.time = src.time;
        for(int i = 0; i < m_sync.GetTFCount(); i++) {
            ENUM_TIMEFRAMES tf = m_sync.GetTF(i);
            Bar b;
            bool has = m_sync.GetBundleHas(src, tf);
            if(has) m_sync.GetBundleBar(src, tf, b);
            m_sync.SetBundleData(dst, tf, b, has);
        }
    }
};

#endif // NAUTILUS_MTFTYPES_MQH
