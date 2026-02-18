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
      int flags = FILE_WRITE|FILE_CSV|FILE_ANSI;
      if(m_common) flags |= FILE_COMMON;
      
      m_handle = FileOpen(m_filename, flags, ',');
      if(m_handle == INVALID_HANDLE)
         PrintFormat("SignalCsvExporter: Failed to open file %s. Error: %d", m_filename, GetLastError());
      else
         PrintFormat("SignalCsvExporter: Exporting signals to %s", m_filename);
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
      _write(bar);
   }
   
   virtual void on_historical_data(const Bar &bar, string sender_id = "") override
   {
      _write(bar);
   }

private:
   void _write(const Bar &bar)
   {
      if(m_handle == INVALID_HANDLE || m_signal == NULL || !m_signal.initialized()) return;

      // Convert nanoseconds back to datetime
      datetime time = (datetime)(bar.ts_event / 1000000000LL);
      int signal_val = (int)m_signal.value();
      
      // Format: 2020.03.02 16:55:18
      string time_str = TimeToString(time, TIME_DATE|TIME_MINUTES|TIME_SECONDS);
      
      FileWrite(m_handle, time_str, signal_val);
   }
};

#endif
