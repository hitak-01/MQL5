//+------------------------------------------------------------------+
//|                                                   DataClient.mqh |
//+------------------------------------------------------------------+
#include "core.mqh"

class DataClient : public IMessageHandler {
public:
  DataClient() {
    MessageBus *bus = MessageBus::GetInstance();
    if(bus != NULL) bus.subscribe("internal.request.bars", GetPointer(this));
    Print("DataClient: Subscribed to 'internal.request.bars'");
  }

  virtual void on_message(const Message &msg) override {
    if (msg.topic == "internal.request.bars") {
      CBarRequest *req_obj = (CBarRequest *)msg.data;
      if (CheckPointer(req_obj) != POINTER_INVALID) {
        string sender = msg.sender_id;  // Capture sender_id for passthrough
        int limit = (int)msg.value;
        if (limit > 0 && req_obj.data.start_time == 0) {
           request_bars_count(req_obj.data.symbol, (ENUM_TIMEFRAMES)req_obj.data.timeframe, limit, sender);
        } else {
           request_bars_range(req_obj.data.symbol, (ENUM_TIMEFRAMES)req_obj.data.timeframe, req_obj.data.start_time, req_obj.data.end_time, sender);
        }
      }
    }
  }

  void request_bars_count(string symbol, ENUM_TIMEFRAMES tf, int count, string sender_id = "") {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);
    ResetLastError();
    // Start from index 0 (+1 count) to include the unconfirmed Bar 0 for seeding
    int copied = CopyRates(symbol, tf, 0, count + 1, rates);
    if (copied > 0) publish_rates_as_bars(symbol, tf, rates, copied, sender_id);
  }

  void request_bars_range(string symbol, ENUM_TIMEFRAMES tf, long start_ts, long end_ts, string sender_id = "") {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);
    int copied = CopyRates(symbol, tf, (datetime)start_ts, (datetime)end_ts, rates);
    if (copied > 0) publish_rates_as_bars(symbol, tf, rates, copied, sender_id);
  }

protected:
  void publish_rates_as_bars(string symbol, ENUM_TIMEFRAMES tf, MqlRates &rates[], int count, string sender_id = "") {
    ENUM_TIMEFRAMES resolved_tf = (tf == PERIOD_CURRENT) ? _Period : tf;
    BarType bt(symbol, resolved_tf);
    string bar_topic = StringFormat("data.bars.%s.%s", symbol, EnumToString(resolved_tf));
    string tick_topic = "data.ticks." + symbol;
    
    MessageBus *bus = MessageBus::GetInstance();
    if(bus == NULL) return;

    // 1. Publish confirmed bars (Indices 0..count-2 are Bars N..1)
    int confirmed_limit = count - 1; 
    for (int i = 0; i < confirmed_limit; i++) {
      Bar bar = Bar::from_rates(rates[i], bt);
      bus.publish(bar_topic, new CBar(bar), 0, sender_id, true);
    }
    
    // 2. Publish unconfirmed Bar 0 (Index count-1) as a Simulated Tick for seeding
    if(count > 0) {
       int bar0_idx = count - 1;
       MqlTick sim_tick;
       ZeroMemory(sim_tick);
       sim_tick.time = rates[bar0_idx].time;
       sim_tick.bid  = rates[bar0_idx].close;
       sim_tick.ask  = rates[bar0_idx].close;
       sim_tick.last = rates[bar0_idx].close;
       sim_tick.volume = rates[bar0_idx].tick_volume;
       
       // Standardized delivery via CTick object
       bus.publish(tick_topic, new CTick(sim_tick, symbol), 0, "DataClient", true);
       PrintFormat("DataClient: Seeded Bar 0 as simulated tick for %s", symbol);
    }
  }
};
