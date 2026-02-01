//+------------------------------------------------------------------+
//|                                                         core.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link "https://google.com"
#property strict

#include <Object.mqh>

// --- Data Types (Nautilus Trader Parity) ---

struct SignalData {
  double value;
  string signal_type;
};

/**
 * Message represents an envelope for data passing through the MessageBus.
 */
struct Message {
  string sender_id;
  long timestamp;
  string topic;  // maps to signal_type
  double value;  // for simple signals
  CObject *data; // for complex data
  bool historical;
};

/**
 * IMessageHandler is the interface for objects that can receive bus messages.
 * Inherits CObject to be compatible with MQL5 collection classes.
 */
class IMessageHandler : public CObject {
public:
  virtual void on_message(const Message &msg) = 0;
};

// --- Data Request: For Gap Filling ---
struct BarRequest {
  string symbol;
  int timeframe;
  long start_time;
  long end_time;
};

class CBarRequest : public CObject {
public:
  BarRequest data;
  CBarRequest(const BarRequest &r) : data(r) {}
};

/**
 * BarSpecification mirrors the Nautilus Trader concept.
 */
class BarSpecification {
public:
  string spec;
  BarSpecification() : spec("") {}
  BarSpecification(string s) : spec(s) {}
};

/**
 * BarType mirrors the Nautilus Trader concept.
 */
class BarType {
public:
  string symbol;
  BarSpecification spec;
  int timeframe; // Nautilus MQL5 Parity: timeframe mapping

  BarType() : symbol(""), timeframe(0) {}
  BarType(string s, ENUM_TIMEFRAMES p) : symbol(s), spec(EnumToString(p)), timeframe((int)p) {}
  BarType(string s, string sp) : symbol(s), spec(sp), timeframe(0) {}

  string id_spec_key() const { return symbol + ":" + spec.spec; }
};

/**
 * Bar structure.
 */
class Bar {
public:
  BarType bar_type;
  double open;
  double high;
  double low;
  double close;
  double volume;
  long ts_event;
  long ts_init;

  Bar()
      : open(0), high(0), low(0), close(0), volume(0), ts_event(0), ts_init(0) {
  }

  static Bar from_rates(const MqlRates &rates, const BarType &bt) {
    Bar bar;
    bar.bar_type = bt;
    bar.open = rates.open;
    bar.high = rates.high;
    bar.low = rates.low;
    bar.close = rates.close;
    bar.volume = (double)rates.tick_volume;
    bar.ts_event = (long)rates.time * 1000000000LL;
    bar.ts_init = (long)rates.time * 1000000000LL;
    return bar;
  }
};

class CBar : public CObject {
public:
  Bar data;
  CBar() {}
  CBar(const Bar &b) : data(b) {}
};

/**
 * Interface for receiving bar data (Nautilus Parity).
 */
class IBarReceiver : public IMessageHandler {
public:
  virtual void handle_bar(const Bar *bar, bool historical) = 0;

  // Bridge from generic message to specific handler
  virtual void on_message(const Message &msg) override {}
};

/**
 * CBarBuilder and CTimeBarAggregator (Omitted here for brevity, keep if needed
 * in future)
 */

class CTick : public CObject {
public:
  MqlTick data;
  CTick() {}
  CTick(const MqlTick &t) : data(t) {}
};

/**
 * Base class for all indicators.
 */
/**
 * Base class for all indicators.
 */
class CIndicator : public CObject {
public:
  CIndicator() {}
  virtual ~CIndicator() {}

  virtual void reset() = 0;
  virtual void handle_bar(const Bar &bar) = 0;
  virtual void handle_tick(const MqlTick &tick) = 0;

  virtual bool has_inputs() const = 0;
  virtual bool initialized() const = 0;
  virtual string name() const = 0;
  virtual double value() const = 0;
};
//+------------------------------------------------------------------+
