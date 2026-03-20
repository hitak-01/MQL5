//+------------------------------------------------------------------+
//|                                                     MTFTypes.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_MTFTYPES_MQH
#define NAUTILUS_MTFTYPES_MQH

#include <nautilus/core.mqh>

class CMTFBarBundle : public CObject {
public:
    datetime time;
    CBar* m1;
    CBar* m5;
    CBar* m15;
    CBar* h1;
    CBar* h4;

    CMTFBarBundle(datetime t) : time(t), m1(NULL), m5(NULL), m15(NULL), h1(NULL), h4(NULL) {}
    ~CMTFBarBundle() {} // m1, m5等のポインタは所有権を持たないのでdeleteしない
};

class CMTFDataFetcher {
private:
    int m_handle;
    ENUM_TIMEFRAMES m_tf;
    string m_symbol;
    CArrayObj m_bars; 
    int m_prev_bars;

public:
    CMTFDataFetcher(string sym, ENUM_TIMEFRAMES tf, string provider_path) {
        m_symbol = sym; m_tf = tf;
        m_handle = iCustom(m_symbol, m_tf, provider_path);
        if(m_handle == INVALID_HANDLE) {
            PrintFormat("ERROR: Failed to create handle for %s, TF: %s, Error: %d", m_symbol, EnumToString(m_tf), GetLastError());
        } else {
            PrintFormat("SUCCESS: Valid handle %d created for TF: %s", m_handle, EnumToString(m_tf));
        }
        m_bars.FreeMode(true); 
        m_prev_bars = 0;
    }
    ~CMTFDataFetcher() { 
        m_bars.Clear();
        if(m_handle != INVALID_HANDLE) IndicatorRelease(m_handle); 
    }
    
    bool Update() {
        if(m_handle == INVALID_HANDLE) return false;
        int calculated = BarsCalculated(m_handle);
        if(calculated <= 0) return false;

        int to_copy = 1;
        if(m_prev_bars == 0 || m_bars.Total() == 0) {
            to_copy = calculated;
            m_bars.Clear();
        } else {
            to_copy = calculated - m_prev_bars;
            if(to_copy < 0) {
                m_bars.Clear();
                to_copy = calculated;
            } else {
                to_copy += 1; 
            }
        }

        double o[], h[], l[], c[], t[], v[];
        int copied_t = CopyBuffer(m_handle, 4, 0, to_copy, t);
        if(copied_t <= 0) return false; 
        
        if(CopyBuffer(m_handle, 0, 0, to_copy, o) <= 0) return false;
        if(CopyBuffer(m_handle, 1, 0, to_copy, h) <= 0) return false;
        if(CopyBuffer(m_handle, 2, 0, to_copy, l) <= 0) return false;
        if(CopyBuffer(m_handle, 3, 0, to_copy, c) <= 0) return false;
        if(CopyBuffer(m_handle, 5, 0, to_copy, v) <= 0) return false;
        
        for(int i = 0; i < copied_t; i++) {
            // バーの開始時刻にタイムフレームの秒数を足して、終了時刻とする
            long ts = (long)((datetime)t[i] + PeriodSeconds(m_tf));
            bool updated = false;

            for(int j = m_bars.Total() - 1; j >= MathMax(0, m_bars.Total() - 5); j--) {
                CBar* existing = (CBar*)m_bars.At(j);
                if(existing.data.ts_event == ts) {
                    existing.data.open = o[i]; 
                    existing.data.high = h[i]; 
                    existing.data.low = l[i]; 
                    existing.data.close = c[i];
                    existing.data.volume = v[i];
                    updated = true;
                    break;
                }
            }
            if(!updated) {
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
            }
        }
        
        m_prev_bars = calculated;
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
};

class CMTFSynchronizer {
private:
    CMTFDataFetcher* f_m1;
    CMTFDataFetcher* f_m5;
    CMTFDataFetcher* f_m15;
    CMTFDataFetcher* f_h1;
    CMTFDataFetcher* f_h4;
    CMTFBarBundle*   m_bundle;

public:
    CMTFSynchronizer(string provider_path) {
        f_m1  = new CMTFDataFetcher(_Symbol, PERIOD_M1,  provider_path);
        f_m5  = new CMTFDataFetcher(_Symbol, PERIOD_M5,  provider_path);
        f_m15 = new CMTFDataFetcher(_Symbol, PERIOD_M15, provider_path);
        f_h1  = new CMTFDataFetcher(_Symbol, PERIOD_H1,  provider_path);
        f_h4  = new CMTFDataFetcher(_Symbol, PERIOD_H4,  provider_path);
        m_bundle = new CMTFBarBundle(0);
    }
    ~CMTFSynchronizer() {
        delete f_m1; delete f_m5; delete f_m15; delete f_h1; delete f_h4;
        delete m_bundle;
    }

    bool UpdateAll() {
        bool ok = true;
        ok &= f_m1.Update();
        ok &= f_m5.Update();
        ok &= f_m15.Update();
        ok &= f_h1.Update();
        ok &= f_h4.Update();
        return ok;
    }

    CMTFBarBundle* SyncAtLevel(datetime arbitrary_time) {
        m_bundle.time = arbitrary_time;
        m_bundle.m1  = f_m1.GetBarByTime(arbitrary_time);
        m_bundle.m5  = f_m5.GetBarByTime(arbitrary_time);
        m_bundle.m15 = f_m15.GetBarByTime(arbitrary_time);
        m_bundle.h1  = f_h1.GetBarByTime(arbitrary_time);
        m_bundle.h4  = f_h4.GetBarByTime(arbitrary_time);
        
        return m_bundle;
    }
};

#endif // NAUTILUS_MTFTYPES_MQH
