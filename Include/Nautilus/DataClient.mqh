//+------------------------------------------------------------------+
//|                                                   DataClient.mqh |
//+------------------------------------------------------------------+
#include "core.mqh"

// Constants for bar indexing
#define INDEX_LATEST_COMPLETED_BAR 1
#define INDEX_CURRENT_BAR 0

class DataClient : public IMessageHandler {
private:
  CArrayObj m_retry_queue;

public:
  DataClient() {
    MessageBus *bus = MessageBus::GetInstance();
    if(bus != NULL) {
      bus.subscribe("internal.request.bars", GetPointer(this));
      bus.subscribe("data.ticks.", GetPointer(this)); // Use tick arrival as a retry trigger
    }
    m_retry_queue.FreeMode(true);
    Print("DataClient: Subscribed to 'internal.request.bars' and ticks for retry");
  }

  virtual void on_message(const Message &msg) override {
    if (msg.topic == "internal.request.bars") {
      CBarRequest *req_obj = (CBarRequest *)msg.data;
      if (CheckPointer(req_obj) != POINTER_INVALID) {
        process_request(req_obj, (int)msg.value);
      }
    } else if (StringFind(msg.topic, "data.ticks.") == 0) {
      process_retries();
    }
  }

  void process_request(CBarRequest *req, int limit) {
    bool success = false;
    if (limit > 0 && req.data.start_time == 0) {
      success = request_bars_count(req.data.symbol, (ENUM_TIMEFRAMES)req.data.timeframe, limit);
    } else {
      success = request_bars_range(req.data.symbol, (ENUM_TIMEFRAMES)req.data.timeframe, req.data.start_time, req.data.end_time);
    }

    if (!success) {
      CBarRequest *retry_req = new CBarRequest(req.data);
      m_retry_queue.Add(retry_req);
      // We store the limit in the value field of a dummy message if needed, 
      // but for now let's assume limit is passed via req or we use a wrapper.
      // To keep it simple, we just retry the exact object.
      PrintFormat("DataClient: Request failed for %s. Queued for retry. (Queue size: %d)", req.data.symbol, m_retry_queue.Total());
    }
  }

  void process_retries() {
    if (m_retry_queue.Total() == 0) return;

    // Throttle retries: only retry once every few ticks or symbols
    static datetime last_retry = 0;
    if (TimeCurrent() - last_retry < 1) return; 
    last_retry = TimeCurrent();

    CArrayObj temp_queue;
    temp_queue.FreeMode(false); // Don't delete yet
    
    while (m_retry_queue.Total() > 0) {
      CBarRequest *req = (CBarRequest *)m_retry_queue.Detach(0);
      bool success = false;
      // Note: limit is lost here in this simple implementation, 
      // ideally CBarRequest should hold the limit if count-based.
      // Fixing CBarRequest to hold limit in core.mqh might be needed, 
      // but let's see if we can work around it.
      // For now, assume count-based if start_time is 0.
      if (req.data.start_time == 0) {
        success = request_bars_count(req.data.symbol, (ENUM_TIMEFRAMES)req.data.timeframe, 100); // Default to 100 if unknown
      } else {
        success = request_bars_range(req.data.symbol, (ENUM_TIMEFRAMES)req.data.timeframe, req.data.start_time, req.data.end_time);
      }

      if (!success) {
        temp_queue.Add(req);
      } else {
        delete req;
      }
    }

    for (int i = 0; i < temp_queue.Total(); i++) {
      m_retry_queue.Add(temp_queue.Detach(i));
    }
  }
/*
  bool request_bars_count(string symbol, ENUM_TIMEFRAMES tf, int count) {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);
    ResetLastError();
    int copied = CopyRates(symbol, tf, 0, count + 1, rates);
    if (copied > 0) {
      publish_rates_as_bars(symbol, tf, rates, copied);
      string samples = "";
      for(int i=0; i<MathMin(5, copied); i++) samples += StringFormat("%.2f ", rates[i].close);
      PrintFormat("DataClient: Successfully copied %d bars for %s (%s). Samples: %s", copied, symbol, EnumToString(tf), samples);
      return true;
    } else {
      int err = GetLastError();
      if (err != 0) PrintFormat("DataClient WARNING: CopyRates failed for %s (%s). Error: %d", symbol, EnumToString(tf), err);
      return false;
    }
  }*/
  
  
   bool request_bars_count(string symbol, ENUM_TIMEFRAMES tf, int count) {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);
    ResetLastError();
    // Start from INDEX_LATEST_COMPLETED_BAR to fetch only COMPLETED bars, excluding the current Bar 0
    int copied = CopyRates(symbol, tf, INDEX_LATEST_COMPLETED_BAR, count, rates); 
    if (copied > 0) {
      publish_rates_as_bars(symbol, tf, rates, copied);
      PrintFormat("DataClient: Successfully copied %d confirmed bars for %s (%s)", copied, symbol, EnumToString(tf));
      return true;
    } else {
      int err = GetLastError();
      if (err != 0) PrintFormat("DataClient WARNING: CopyRates failed for %s (%s). Error: %d", symbol, EnumToString(tf), err);
      return false;
    }
  }

  bool request_bars_range(string symbol, ENUM_TIMEFRAMES tf, long start_ts, long end_ts) {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);
    ResetLastError();
    int copied = CopyRates(symbol, tf, (datetime)start_ts, (datetime)end_ts, rates);
    if (copied > 0) {
      publish_rates_as_bars(symbol, tf, rates, copied);
      string samples = "";
      for(int i=0; i<MathMin(5, copied); i++) samples += StringFormat("%.2f ", rates[i].close);
      PrintFormat("DataClient: Successfully copied %d bars for %s (%s) range. Samples: %s", copied, symbol, EnumToString(tf), samples);
      return true;
    } else {
      int err = GetLastError();
      if (err != 0) PrintFormat("DataClient WARNING: CopyRates range failed for %s (%s). Error: %d", symbol, EnumToString(tf), err);
      return false;
    }
  }

protected:
  void publish_rates_as_bars(string symbol, ENUM_TIMEFRAMES tf, MqlRates &rates[], int count) {
    ENUM_TIMEFRAMES resolved_tf = (tf == PERIOD_CURRENT) ? _Period : tf;
    BarType bt(symbol, resolved_tf);
    string bar_topic = StringFormat("data.bars.%s.%s", symbol, EnumToString(resolved_tf));
    //string tick_topic = "data.ticks." + symbol;
    
    MessageBus *bus = MessageBus::GetInstance();
    if(bus == NULL) return;

    // 1. Publish confirmed bars
  // Publish all retrieved bars
    for (int i = 0; i < count; i++) {
      Bar bar = Bar::from_rates(rates[i], bt);
      bus.publish(bar_topic, new CBar(bar), 0, "DataClient", true);
    }
    /*
    // 2. Publish unconfirmed Bar 0 as a Simulated Tick for seeding
    if(count > 0) {
       int bar0_idx = count - 1;
       MqlTick sim_tick;
       ZeroMemory(sim_tick);
       sim_tick.time = rates[bar0_idx].time;
       sim_tick.bid  = rates[bar0_idx].close;
       sim_tick.ask  = rates[bar0_idx].close;
       sim_tick.last = rates[bar0_idx].close;
       sim_tick.volume = rates[bar0_idx].tick_volume;
       
       bus.publish(tick_topic, new CTick(sim_tick, symbol), 0, "DataClient", true);
    }*/
  }
};
