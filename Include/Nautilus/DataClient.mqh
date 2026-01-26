// ###<Experts/Examples/MACD Sample.mq5> mqh
//+------------------------------------------------------------------+
//|                                                   DataClient.mqh |
//|                                  Copyright 2024, Nautilus Trader |
//|                                      https://nautilus_trader.io/ |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, Nautilus Trader"
#property link "https://nautilus_trader.io/"

#include "core.mqh"

/**
 * DataClient
 * Handles data fetching and injection via MessageBus (Nautilus Style)
 */
class DataClient : public IMessageHandler {
public:
  DataClient() {
    MessageBus::GetInstance().subscribe("internal.request.bars",
                                        GetPointer(this));
  }

  virtual void on_message(const Message &msg) override {
    if (msg.topic == "internal.request.bars") {
      CBarRequest *req_obj = (CBarRequest *)msg.data;
      if (CheckPointer(req_obj) != POINTER_INVALID) {
        int limit = (int)msg.value;
        
        if (limit > 0 && req_obj.data.start_time == 0) {
           request_bars_count(req_obj.data.symbol,
                               (ENUM_TIMEFRAMES)req_obj.data.timeframe,
                               limit);
        } else {
           request_bars_range(req_obj.data.symbol,
                               (ENUM_TIMEFRAMES)req_obj.data.timeframe,
                               req_obj.data.start_time, req_obj.data.end_time);
        }
      }
    }
  }

  void request_bars_count(string symbol, ENUM_TIMEFRAMES tf, int count) {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);

    int copied = CopyRates(symbol, tf, 0, count, rates);
    if (copied <= 0) return;

    publish_rates_as_bars(symbol, tf, rates, copied);
  }

  void request_bars_range(string symbol, ENUM_TIMEFRAMES tf, long start_ts,
                          long end_ts) {
    MqlRates rates[];
    ArraySetAsSeries(rates, false);

    int copied = CopyRates(symbol, tf, (datetime)start_ts, (datetime)end_ts, rates);
    if (copied <= 0) return;

    publish_rates_as_bars(symbol, tf, rates, copied);
  }

protected:
  void publish_rates_as_bars(string symbol, ENUM_TIMEFRAMES tf, MqlRates &rates[], int count) {
    BarType bt;
    bt.symbol = symbol;
    bt.spec = BarSpecification(EnumToString(tf));
    bt.timeframe = (int)tf;

    string topic = StringFormat("data.bars.%s.%s", symbol, EnumToString(tf));

    for (int i = 0; i < count; i++) {
      Bar bar = Bar::from_rates(rates[i], bt);
      MessageBus::GetInstance().publish(topic, new CBar(bar), 0,
                                        "DataClient", true);
    }
  }
};
