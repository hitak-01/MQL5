//+------------------------------------------------------------------+
//|                                         SignalCsvExporter.mqh    |
//|                                  Copyright 2026, Antigravity AI  |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_SIGNAL_CSV_EXPORTER_MQH
#define NAUTILUS_SIGNAL_CSV_EXPORTER_MQH

#include <nautilus/core.mqh>
#include <nautilus/Signal.mqh>

/**
 * CSignalCsvExporter
 * An Actor that monitors a CSignal and exports its values to a CSV file.
 * Format: YYYY.MM.DD HH:MM:SS,signal_value
 */
class CSignalCsvExporter : public Actor
{
private:
   CSignal *m_signal;
   int      m_handle;
   string   m_filename;
   bool     m_common;

public:
   /**
    * Constructor
    * @param sig The signal object to monitor.
    * @param filename The name of the CSV file.
    * @param common If true, saves to the Common/Files directory.
    */
   CSignalCsvExporter(CSignal *sig, string filename, bool common = true) 
      : Actor("SignalCsvExporter"), m_signal(sig), m_filename(filename), m_common(common)
   {
      // Strategy Tester does not support FILE_COMMON for writing in many cases
      if(MQLInfoInteger(MQL_TESTER))
         m_common = false;

      int flags = FILE_WRITE|FILE_CSV|FILE_ANSI;
      if(m_common) flags |= FILE_COMMON;
      
      m_handle = FileOpen(m_filename, flags, ',');
      
      // Fallback: If opening in Common fails (Error 5004), try Local Files
      if(m_handle == INVALID_HANDLE && m_common)
      {
         int err = GetLastError();
         PrintFormat("SignalCsvExporter: Common folder open failed (Error %d). Falling back to Local Files...", err);
         m_common = false;
         m_handle = FileOpen(m_filename, FILE_WRITE|FILE_CSV|FILE_ANSI, ',');
      }

      if(m_handle == INVALID_HANDLE)
      {
         int err = GetLastError();
         PrintFormat("SignalCsvExporter: Failed to open file %s. Error: %d", m_filename, err);
         if(err == 5004)
            Print("Tip: Error 5004 often means the file is already open in another application (like Excel) or there are permission issues.");
      }
      else
      {
         PrintFormat("SignalCsvExporter: Exporting signals to %s (%s)", 
                     m_filename, m_common ? "Common/Files" : "Local/Files");
      }
   }

   ~CSignalCsvExporter()
   {
      if(m_handle != INVALID_HANDLE)
      {
         FileClose(m_handle);
         m_handle = INVALID_HANDLE;
      }
   }

   virtual void on_start() override
   {
      // Subscribing to the same timeframe as the indicator/signal
      subscribe_bars(_Symbol, _Period);
      
      // Ensure the signal transparency: register it so it receives handle_bar calls
      BarType bt(_Symbol, _Period);
      register_indicator_for_bars(bt, m_signal);
   }

   /**
    * Called whenever a new bar is formed (live or historical backfill).
    */
   virtual void on_bar(const Bar &bar) override
   {
      PrintFormat("SignalCsvExporter: on_bar received. Time: %s", TimeToString((datetime)(bar.ts_event/1000000000LL)));
      _write(bar);
   }
   
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override
   {
      PrintFormat("SignalCsvExporter: on_historical_data received. Time: %s", TimeToString((datetime)(bar.ts_event/1000000000LL)));
      _write(bar);
   }

private:
   void _write(const Bar &bar)
   {
      if(m_handle == INVALID_HANDLE) {
         Print("SignalCsvExporter: Write failed - Invalid File Handle");
         return;
      }
      if(m_signal == NULL) {
         Print("SignalCsvExporter: Write failed - Signal object is NULL");
         return;
      }
      if(!m_signal.initialized()) {
         // This is a common reason: Indicators need some bars to initialize
         Print("SignalCsvExporter: Write skipped - Signal not yet initialized (waiting for more data)");
         return;
      }

      // Convert nanoseconds back to datetime
      datetime time = (datetime)(bar.ts_event / 1000000000LL);
      int signal_val = (int)m_signal.value();
      
      // Format: 2020.03.02 16:55:18
      string time_str = TimeToString(time, TIME_DATE|TIME_MINUTES|TIME_SECONDS);
      
      PrintFormat("SignalCsvExporter: Writing to CSV -> %s, %d", time_str, signal_val);
      
      FileWrite(m_handle, time_str, signal_val);
      FileFlush(m_handle); // Ensure data is written even if tester is stopped abruptly
   }
};

#endif
