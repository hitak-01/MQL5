//+------------------------------------------------------------------+
//|                                              SignalRunner.mqh    |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_SIGNAL_RUNNER_MQH
#define NAUTILUS_SIGNAL_RUNNER_MQH

#include <Nautilus/core.mqh>
#include <Nautilus/Signal.mqh>
#include <Nautilus/DataClient.mqh>

/**
 * CSignalHistoryRunner
 * Encapsulates the logic of flowing a sequence of bars through a signal once,
 * similar to how a script processes historical data.
 */
class CSignalHistoryRunner
{
protected:
   CSignal    *m_signal;
   DataClient  m_data_client;
   bool        m_own_signal;

public:
   CSignalHistoryRunner(CSignal *sig, bool own_signal = false) 
      : m_signal(sig), m_own_signal(own_signal) {}
   
   virtual ~CSignalHistoryRunner() 
   {
      if(m_own_signal && CheckPointer(m_signal) == POINTER_DYNAMIC)
         delete m_signal;
   }
   
   /**
    * Executes the historical pass.
    * @param bt The bar type (symbol/period)
    * @param history_limit Number of bars to process for output (0 for all)
    * @param warmup_bars Extra bars to fetch for indicator stability
    * @return Number of bars processed in the output range
    */
   virtual int Run(BarType &bt, int history_limit, int warmup_bars = 200)
   {
      CArrayObj bar_objects;
      bar_objects.FreeMode(true);
      
      datetime end_time = TimeCurrent();
      datetime start_time = end_time - (history_limit + warmup_bars) * PeriodSeconds((ENUM_TIMEFRAMES)bt.timeframe);
      
      PrintFormat("SignalRunner: Fetching history for %s %s...", bt.symbol, bt.spec.spec);
      
      int copied = m_data_client.fetch_bars(bt, start_time, end_time, bar_objects);
      if(copied <= 0) 
      {
         Print("SignalRunner: Failed to fetch bars.");
         return 0;
      }
      
      int processed = 0;
      int total = bar_objects.Total();
      
      // Reset signal before running history to ensure clean state
      m_signal.reset();
      
      for(int i = 0; i < total; i++)
      {
         CBar *b_obj = (CBar*)bar_objects.At(i);
         if(b_obj == NULL) continue;
         
         // Flow bar into the signal logic
         m_signal.handle_bar(b_obj.data);
         
         // Trigger step if initialized
         if(m_signal.initialized())
         {
            // Check if we are within the requested output range
            // (If history_limit is 0, we process everything that's initialized)
            if(history_limit == 0 || i >= total - history_limit)
            {
               OnStep(b_obj, m_signal);
               processed++;
            }
         }
      }
      
      return processed;
   }
   
   // Hook for actions per bar (to be overridden)
   virtual void OnStep(CBar *bar, CSignal *signal) {}
};

/**
 * CSignalCsvExporterTask
 * Specialized runner that exports signal values to a CSV file.
 */
class CSignalCsvExporterTask : public CSignalHistoryRunner
{
private:
   int m_handle;
   string m_filename;

public:
   CSignalCsvExporterTask(CSignal *sig, string filename, bool common = true, bool own_signal = false)
      : CSignalHistoryRunner(sig, own_signal), m_filename(filename)
   {
      int flags = FILE_WRITE|FILE_CSV|FILE_ANSI;
      if(common) flags |= FILE_COMMON;
      m_handle = FileOpen(m_filename, flags, ',');
      
      if(m_handle == INVALID_HANDLE)
         PrintFormat("SignalCsvExporterTask: Error opening file %s. Code: %d", filename, GetLastError());
   }
   
   virtual ~CSignalCsvExporterTask()
   {
      if(m_handle != INVALID_HANDLE) FileClose(m_handle);
   }
   
   virtual void OnStep(CBar *bar, CSignal *signal) override
   {
      if(m_handle == INVALID_HANDLE) return;
      
      datetime time_sec = (datetime)(bar.data.ts_event / 1000000000LL);
      int signal_val = (int)signal.value();
      string time_str = TimeToString(time_sec, TIME_DATE|TIME_MINUTES|TIME_SECONDS);
      
      FileWrite(m_handle, time_str, signal_val);
   }
};

#endif
