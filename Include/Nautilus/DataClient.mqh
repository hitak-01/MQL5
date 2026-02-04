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
      success = request_bars_count(req.data.symbol, (ENUM_TIMEFRAMES)req.data.timeframe, limit, req.data.request_id);
    } else {
      success = request_bars_range(req.data.symbol, (ENUM_TIMEFRAMES)req.data.timeframe, req.data.start_time, req.data.end_time, req.data.request_id);
    }

    if (!success) {
      CBarRequest *retry_req = new CBarRequest(req.data);
      m_retry_queue.Add(retry_req);
      PrintFormat("DataClient: Request failed for %s. Queued for retry. (Queue size: %d)", req.data.symbol, m_retry_queue.Total());
    }
  }

  void process_retries() {
    if (m_retry_queue.Total() == 0) return;

    static datetime last_retry = 0;
    if (TimeCurrent() - last_retry < 1) return; 
    last_retry = TimeCurrent();

    CArrayObj temp_queue;
    temp_queue.FreeMode(false); 
    
    while (m_retry_queue.Total() > 0) {
      CBarRequest *req = (CBarRequest *)m_retry_queue.Detach(0);
      bool success = false;
    
      if (req.data.start_time == 0) {
        success = request_bars_count(req.data.symbol, (ENUM_TIMEFRAMES)req.data.timeframe, 100, req.data.request_id); 
      } else {
        success = request_bars_range(req.data.symbol, (ENUM_TIMEFRAMES)req.data.timeframe, req.data.start_time, req.data.end_time, req.data.request_id);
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

  
   bool request_bars_count(string symbol, ENUM_TIMEFRAMES tf, int count, string request_id = "") {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);
    ResetLastError();
    int copied = CopyRates(symbol, tf, INDEX_LATEST_COMPLETED_BAR, count, rates); 
    if (copied > 0) {
      publish_rates_as_bars(symbol, tf, rates, copied, request_id);
      PrintFormat("DataClient: Successfully copied %d confirmed bars for %s (%s)", copied, symbol, EnumToString(tf));
      return true;
    } else {
      int err = GetLastError();
      if (err != 0) PrintFormat("DataClient WARNING: CopyRates failed for %s (%s). Error: %d", symbol, EnumToString(tf), err);
      return false;
    }
  }

  bool request_bars_range(string symbol, ENUM_TIMEFRAMES tf, long start_ts, long end_ts, string request_id = "") {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);
    ResetLastError();
    int copied = CopyRates(symbol, tf, (datetime)start_ts, (datetime)end_ts, rates);
    if (copied > 0) {
      publish_rates_as_bars(symbol, tf, rates, copied, request_id);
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

  int fetch_bars(const BarType &bt, datetime start_time, datetime end_time, CArrayObj &out_bars) {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);
    ResetLastError();
    int copied = CopyRates(bt.symbol, (ENUM_TIMEFRAMES)bt.timeframe, start_time, end_time, rates);
    if (copied > 0) {
      for (int i = 0; i < copied; i++) {
        Bar bar = Bar::from_rates(rates[i], bt);
        out_bars.Add(new CBar(bar));
      }
      return copied;
    }
    return 0;
  }

protected:
  void publish_rates_as_bars(string symbol, ENUM_TIMEFRAMES tf, MqlRates &rates[], int count, string request_id) {
    ENUM_TIMEFRAMES resolved_tf = (tf == PERIOD_CURRENT) ? _Period : tf;
    BarType bt(symbol, resolved_tf);
    
    // Use unique topic if request_id is present
    string bar_topic;
    if (request_id != "") {
        bar_topic = StringFormat("data.bars.%s.%s.req_%s", symbol, EnumToString(resolved_tf), request_id);
    } else {
        bar_topic = StringFormat("data.bars.%s.%s", symbol, EnumToString(resolved_tf));
    }
    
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
