//+------------------------------------------------------------------+
//|                                                     MTFTypes.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_MTFTYPES_MQH
#define NAUTILUS_MTFTYPES_MQH

#include <nautilus/core.mqh>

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

class CMTFDataFetcher {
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
};

class CMTFSynchronizer {
private:
    CMTFDataFetcher* f_m1;
    CMTFDataFetcher* f_m5;
    CMTFDataFetcher* f_m15;
    CMTFDataFetcher* f_h1;
    CMTFDataFetcher* f_h4;
    CMTFDataFetcher* f_d1;
    CMTFBarBundle*   m_bundle;
    STFSelection     m_tf_sel;

private:
    void InitFetchers(string provider_path, bool include_latest) {
        f_m1  = (m_tf_sel.use_m1)  ? new CMTFDataFetcher(_Symbol, PERIOD_M1,  provider_path, include_latest) : NULL;
        f_m5  = (m_tf_sel.use_m5)  ? new CMTFDataFetcher(_Symbol, PERIOD_M5,  provider_path, include_latest) : NULL;
        f_m15 = (m_tf_sel.use_m15) ? new CMTFDataFetcher(_Symbol, PERIOD_M15, provider_path, include_latest) : NULL;
        f_h1  = (m_tf_sel.use_h1)  ? new CMTFDataFetcher(_Symbol, PERIOD_H1,  provider_path, include_latest) : NULL;
        f_h4  = (m_tf_sel.use_h4)  ? new CMTFDataFetcher(_Symbol, PERIOD_H4,  provider_path, include_latest) : NULL;
        f_d1  = (m_tf_sel.use_d1)  ? new CMTFDataFetcher(_Symbol, PERIOD_D1,  provider_path, include_latest) : NULL;
        m_bundle = new CMTFBarBundle(0);
    }

public:
    CMTFSynchronizer(string provider_path, bool include_latest, const STFSelection &selection) {
        m_tf_sel = selection;
        InitFetchers(provider_path, include_latest);
    }
    
    CMTFSynchronizer(string provider_path, bool include_latest = false) {
        STFSelection sel;
        m_tf_sel = sel;
        InitFetchers(provider_path, include_latest);
    }
    ~CMTFSynchronizer() {
        if(f_m1 != NULL)  delete f_m1;  if(f_m5 != NULL)  delete f_m5;  if(f_m15 != NULL) delete f_m15;
        if(f_h1 != NULL)  delete f_h1;  if(f_h4 != NULL)  delete f_h4;  if(f_d1 != NULL)  delete f_d1;
        delete m_bundle;
    }

    bool UpdateAll() {
        bool ok = true;
        if(f_m1 != NULL)  ok &= f_m1.Update();
        if(f_m5 != NULL)  ok &= f_m5.Update();
        if(f_m15 != NULL) ok &= f_m15.Update();
        if(f_h1 != NULL)  ok &= f_h1.Update();
        if(f_h4 != NULL)  ok &= f_h4.Update();
        if(f_d1 != NULL)  ok &= f_d1.Update();
        return ok;
    }

    CMTFBarBundle* SyncAtLevel(datetime arbitrary_time) {
        m_bundle.time = arbitrary_time;
        
        CBar* b;
        b = (f_m1 != NULL) ? f_m1.GetBarByTime(arbitrary_time - PeriodSeconds(PERIOD_M1)) : NULL;
        if(b != NULL) { m_bundle.m1 = b.data; m_bundle.has_m1 = true; } else { m_bundle.has_m1 = false; }
        
        b = (f_m5 != NULL) ? f_m5.GetBarByTime(arbitrary_time - PeriodSeconds(PERIOD_M5)) : NULL;
        if(b != NULL) { m_bundle.m5 = b.data; m_bundle.has_m5 = true; } else { m_bundle.has_m5 = false; }
        
        b = (f_m15 != NULL) ? f_m15.GetBarByTime(arbitrary_time - PeriodSeconds(PERIOD_M15)) : NULL;
        if(b != NULL) { m_bundle.m15 = b.data; m_bundle.has_m15 = true; } else { m_bundle.has_m15 = false; }
        
        b = (f_h1 != NULL) ? f_h1.GetBarByTime(arbitrary_time - PeriodSeconds(PERIOD_H1)) : NULL;
        if(b != NULL) { m_bundle.h1 = b.data; m_bundle.has_h1 = true; } else { m_bundle.has_h1 = false; }
        
        b = (f_h4 != NULL) ? f_h4.GetBarByTime(arbitrary_time - PeriodSeconds(PERIOD_H4)) : NULL;
        if(b != NULL) { m_bundle.h4 = b.data; m_bundle.has_h4 = true; } else { m_bundle.has_h4 = false; }
        
        b = (f_d1 != NULL) ? f_d1.GetBarByTime(arbitrary_time - PeriodSeconds(PERIOD_D1)) : NULL;
        if(b != NULL) { m_bundle.d1 = b.data; m_bundle.has_d1 = true; } else { m_bundle.has_d1 = false; }
        
        return m_bundle;
    }

    /**
     * @brief 指定TFの fetcher から直接 bar shift を計算する（iBarShift 代替）
     */
    int GetBarShift(ENUM_TIMEFRAMES tf, datetime target_time) const {
        switch(tf) {
            case PERIOD_M1:  return (f_m1  != NULL) ? f_m1.GetBarShift(target_time)  : -1;
            case PERIOD_M5:  return (f_m5  != NULL) ? f_m5.GetBarShift(target_time)  : -1;
            case PERIOD_M15: return (f_m15 != NULL) ? f_m15.GetBarShift(target_time) : -1;
            case PERIOD_H1:  return (f_h1  != NULL) ? f_h1.GetBarShift(target_time)  : -1;
            case PERIOD_H4:  return (f_h4  != NULL) ? f_h4.GetBarShift(target_time)  : -1;
            case PERIOD_D1:  return (f_d1  != NULL) ? f_d1.GetBarShift(target_time)  : -1;
        }
        return -1;
    }

    CMTFDataFetcher* GetFetcher(ENUM_TIMEFRAMES tf) const {
        switch(tf) {
            case PERIOD_M1:  return f_m1;
            case PERIOD_M5:  return f_m5;
            case PERIOD_M15: return f_m15;
            case PERIOD_H1:  return f_h1;
            case PERIOD_H4:  return f_h4;
            case PERIOD_D1:  return f_d1;
        }
        return NULL;
    }

    /**
     * @brief 有効なTFのうち最も小さいTFの最古のバーの時刻を取得する
     * @return 最古のバー時刻。全TFでバーが存在しない場合は 0 を返す。
     */
    datetime GetOldestTimeOfSmallestTF() const {
        if(f_m1  != NULL && f_m1.Total() > 0)  return (datetime)f_m1.At(0).data.ts_event;
        if(f_m5  != NULL && f_m5.Total() > 0)  return (datetime)f_m5.At(0).data.ts_event;
        if(f_m15 != NULL && f_m15.Total() > 0) return (datetime)f_m15.At(0).data.ts_event;
        if(f_h1  != NULL && f_h1.Total() > 0)  return (datetime)f_h1.At(0).data.ts_event;
        if(f_h4  != NULL && f_h4.Total() > 0)  return (datetime)f_h4.At(0).data.ts_event;
        if(f_d1  != NULL && f_d1.Total() > 0)  return (datetime)f_d1.At(0).data.ts_event;
        return 0;
    }

    /**
     * @brief 有効なTFのうち最も小さいTFの最新のバーの時刻を取得する
     * @return 最新のバー時刻。全TFでバーが存在しない場合は 0 を返す。
     */
    datetime GetNewestTimeOfSmallestTF() const {
        if(f_m1  != NULL && f_m1.Total() > 0)  return (datetime)f_m1.At(f_m1.Total() - 1).data.ts_event;
        if(f_m5  != NULL && f_m5.Total() > 0)  return (datetime)f_m5.At(f_m5.Total() - 1).data.ts_event;
        if(f_m15 != NULL && f_m15.Total() > 0) return (datetime)f_m15.At(f_m15.Total() - 1).data.ts_event;
        if(f_h1  != NULL && f_h1.Total() > 0)  return (datetime)f_h1.At(f_h1.Total() - 1).data.ts_event;
        if(f_h4  != NULL && f_h4.Total() > 0)  return (datetime)f_h4.At(f_h4.Total() - 1).data.ts_event;
        if(f_d1  != NULL && f_d1.Total() > 0)  return (datetime)f_d1.At(f_d1.Total() - 1).data.ts_event;
        return 0;
    }

    /**
     * @brief 有効な全TFのバー総数を返す（増加検知用）
     */
    int GetTotalBarsCount() const {
        int total = 0;
        if(f_m1  != NULL) total += f_m1.Total();
        if(f_m5  != NULL) total += f_m5.Total();
        if(f_m15 != NULL) total += f_m15.Total();
        if(f_h1  != NULL) total += f_h1.Total();
        if(f_h4  != NULL) total += f_h4.Total();
        if(f_d1  != NULL) total += f_d1.Total();
        return total;
    }

    /**
     * @brief 最小の有効TFが欠損しているのに上位TFが存在する状態か判定（例外検知用）
     */
    bool IsSmallestTFMissingButUpperHit(const CMTFBarBundle* b) const {
        if (m_tf_sel.use_m1)  return (!b.has_m1  && (b.has_m5  || b.has_m15 || b.has_h1 || b.has_h4 || b.has_d1));
        if (m_tf_sel.use_m5)  return (!b.has_m5  && (b.has_m15 || b.has_h1  || b.has_h4 || b.has_d1));
        if (m_tf_sel.use_m15) return (!b.has_m15 && (b.has_h1  || b.has_h4  || b.has_d1));
        if (m_tf_sel.use_h1)  return (!b.has_h1  && (b.has_h4  || b.has_d1));
        if (m_tf_sel.use_h4)  return (!b.has_h4  && (b.has_d1));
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
    CMTFBundleProvider(string provider_path, bool include_latest, const STFSelection &selection, int lookback_mins = 0) 
        : m_lookback_minutes(lookback_mins), m_last_sync_time(0), m_prev_total_bars(0) {
        m_bundles.FreeMode(true);
        m_sync = new CMTFSynchronizer(provider_path, include_latest, selection);
        
        string active_tfs = "Enabled TFs: ";
        if(selection.use_m1)  active_tfs += "M1 ";
        if(selection.use_m5)  active_tfs += "M5 ";
        if(selection.use_m15) active_tfs += "M15 ";
        if(selection.use_h1)  active_tfs += "H1 ";
        if(selection.use_h4)  active_tfs += "H4 ";
        if(selection.use_d1)  active_tfs += "D1";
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
        datetime current_min = TimeCurrent()-60;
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
            bool any_hit = src.has_m1 || src.has_m5 || src.has_m15 || src.has_h1 || src.has_h4 || src.has_d1;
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
        dst.m1 = src.m1;   dst.has_m1 = src.has_m1;
        dst.m5 = src.m5;   dst.has_m5 = src.has_m5;
        dst.m15 = src.m15; dst.has_m15 = src.has_m15;
        dst.h1 = src.h1;   dst.has_h1 = src.has_h1;
        dst.h4 = src.h4;   dst.has_h4 = src.has_h4;
        dst.d1 = src.d1;   dst.has_d1 = src.has_d1;
    }
};

#endif // NAUTILUS_MTFTYPES_MQH
