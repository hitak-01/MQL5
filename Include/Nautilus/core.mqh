//+------------------------------------------------------------------+
//|                                                         core.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#ifndef NAUTILUS_CORE_MQH
#define NAUTILUS_CORE_MQH

#include <Object.mqh>
#include <Arrays\ArrayObj.mqh>
#include "Topics.mqh"
class CIndicator;
/**
 * 1. BASE STRUCTURES
 */
struct Message {
   string sender_id;
   long timestamp;
   string topic;
   double value;
   CObject *data;
   bool historical;
};

class IMessageHandler : public CObject {
public:
   virtual void on_message(const Message &msg) = 0;
};

class CSubscription : public CObject {
public:
   string topic;
   IMessageHandler* handler;
   CSubscription(string t, IMessageHandler* h) : topic(t), handler(h) {}
};

class CPendingMessage : public CObject {
public:
   Message msg;
   CPendingMessage(const Message &m) : msg(m) {}
};

/**
 * 2. MESSAGE BUS (Singleton)
 */
class MessageBus {
private:
   static MessageBus* m_instance;
   CArrayObj m_subscriptions;
   CArrayObj m_queue;
   bool m_is_publishing;

   MessageBus() : m_is_publishing(false) { m_queue.FreeMode(true); }

   void DeliverMessage(const Message &msg) {
      int match_count = 0;
      for(int i = 0; i < m_subscriptions.Total(); i++) {
         CSubscription* s = (CSubscription*)m_subscriptions.At(i);
         if(s.topic == msg.topic){// || (s.topic != "" && StringFind(msg.topic, s.topic) == 0)) {
            match_count++;
            if(CheckPointer(s.handler) != POINTER_INVALID) s.handler.on_message(msg);
         }
      }
      if(IsBarTopic(msg.topic) && match_count == 0)
         PrintFormat("MessageBus: Topic %s published but 0 subscribers found", msg.topic);
   }

public:
   static MessageBus* GetInstance() {
      if(m_instance == NULL) m_instance = new MessageBus();
      return m_instance;
   }
   static void ReleaseInstance() {
      if(CheckPointer(m_instance) == POINTER_DYNAMIC) { delete m_instance; m_instance = NULL; }
   }
   void subscribe(string topic, IMessageHandler* handler) {
      if(handler == NULL) return;
      // Prevent duplicate subscriptions
      for(int i=0; i<m_subscriptions.Total(); i++) {
         CSubscription* s = (CSubscription*)m_subscriptions.At(i);
         if(s.topic == topic && s.handler == handler) return;
      }
      m_subscriptions.Add(new CSubscription(topic, handler));
   }
   void publish(string topic, CObject* data, double val = 0.0, string snd = "", bool hist = false) {
      Message msg;
      msg.topic = topic;
      msg.data = data;
      msg.value = val;
      msg.sender_id = snd;
      msg.historical = hist;
      msg.timestamp = TimeCurrent();

      m_queue.Add(new CPendingMessage(msg));
      if(m_is_publishing) return;

      m_is_publishing = true;
      while(m_queue.Total() > 0) {
         CPendingMessage *pm = (CPendingMessage*)m_queue.Detach(0);
         DeliverMessage(pm.msg);
         
         // Fix: Memory Leak - Delete data object AFTER delivery
         if(CheckPointer(pm.msg.data) == POINTER_DYNAMIC) 
         {
            delete pm.msg.data;
         }
         
         if(CheckPointer(pm) == POINTER_DYNAMIC) delete pm;
      }
      m_is_publishing = false;
   }
};
static MessageBus* MessageBus::m_instance = NULL;

/**
 * 3. NAUTILUS TYPES
 */
class InstrumentId : public CObject {
public:
   string symbol, venue;
   InstrumentId() : symbol(""), venue("") {}
   InstrumentId(string s, string v = "UNKNOWN") : symbol(s), venue(v) {}
};

struct BarRequest {
   string symbol;
   int timeframe;
   long start_time;
   long end_time;
   string request_id; // Unique identifier for routing
};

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

class CBarRequest : public CObject {
public:
   BarRequest data;
   CBarRequest(const BarRequest &r) : data(r) {}
};

class BarSpecification : public CObject {
public:
   string spec;
   BarSpecification() : spec("") {}
   BarSpecification(string s) : spec(s) {}
};

class BarType {
public:
   string symbol;
   BarSpecification spec;
   int timeframe;
   BarType() : symbol(""), timeframe(0) {}
   BarType(string s, ENUM_TIMEFRAMES p = PERIOD_CURRENT) {
      ENUM_TIMEFRAMES resolved = (p == PERIOD_CURRENT) ? _Period : p;
      symbol = s;
      spec.spec = EnumToString(resolved);
      timeframe = (int)resolved;
   }
   string id_spec_key() const { return symbol + "." + spec.spec; }
};

class Bar {
public:
   BarType bar_type;
   double open, high, low, close, volume;
   long ts_event, ts_init;
   Bar() : open(0), high(0), low(0), close(0), volume(0), ts_event(0), ts_init(0) {}
   static Bar from_rates(const MqlRates &rates, const BarType &bt) {
      Bar bar;
      bar.bar_type = bt; bar.open = rates.open; bar.high = rates.high;
      bar.low = rates.low; bar.close = rates.close;
      bar.volume = (double)rates.tick_volume;
      bar.ts_event = (long)rates.time; 
      bar.ts_init = (long)rates.time;
      return bar;
   }
};

class CBar : public CObject { public: Bar data; CBar() {} CBar(const Bar &b) : data(b) {} };
class CTick : public CObject { public: MqlTick data; string symbol; CTick() {} CTick(const MqlTick &t, string sym) : data(t), symbol(sym) {} };

class IBarReceiver : public IMessageHandler {
public:
   virtual void handle_bar(const Bar &bar, bool historical, string sender_id = "") = 0;
   virtual void on_message(const Message &msg) override {}
};
/*
class CIndicator : public CObject {
public:
   virtual void reset() = 0;
   virtual void handle_bar(const Bar &bar) {}
   virtual void handle_tick(const MqlTick &tick) {}
   virtual bool initialized() const = 0;
   virtual double value() const = 0;
   virtual string name() const = 0;
   virtual bool has_inputs() const = 0;
};
*/
class IBarObserver {
public:
   virtual void on_bar(const Bar &bar) = 0;
};

/**
 * 4. ACTOR SYSTEM (Integrated for 0-error stability)
 */
class CIndicatorBucket : public CObject {
public:
   string m_key; CIndicator* m_indicators[];
   CIndicatorBucket(string key) : m_key(key) {}
   void add(CIndicator *ind) {
      for(int i=0; i<ArraySize(m_indicators); i++) if(m_indicators[i] == ind) return;
      int s = ArraySize(m_indicators); ArrayResize(m_indicators, s+1); m_indicators[s] = ind;
   }
};

class Actor : public IBarReceiver {
protected:
   string m_actor_id; ENUM_TIMEFRAMES m_timeframe;
   CArrayObj m_buckets_bars, m_buckets_ticks;
   IBarObserver* m_bar_observers[];
   CIndicator* m_all_indicators[];

   CIndicatorBucket* _get_bucket(CArrayObj &list, string key) {
      for(int i=0; i<list.Total(); i++) { CIndicatorBucket *b = (CIndicatorBucket*)list.At(i); if(b.m_key == key) return b; }
      return NULL;
   }
   void _add_global(CIndicator *ind) {
      for(int i=0; i<ArraySize(m_all_indicators); i++) if(m_all_indicators[i] == ind) return;
      int s = ArraySize(m_all_indicators); ArrayResize(m_all_indicators, s+1); m_all_indicators[s] = ind;
   }

public:
   Actor(string name, ENUM_TIMEFRAMES tf = PERIOD_CURRENT) {
      static int counter = 0; m_actor_id = StringFormat("%s#%d", name, ++counter);
      m_timeframe = (tf == PERIOD_CURRENT) ? _Period : tf;
   }
   virtual ~Actor() { 
      m_buckets_bars.Clear(); m_buckets_ticks.Clear();
      ArrayFree(m_bar_observers); ArrayFree(m_all_indicators);
   }

   void register_indicator_for_bars(const BarType &bt, CIndicator* ind) {
      CIndicatorBucket *b = _get_bucket(m_buckets_bars, bt.id_spec_key());
      if(b == NULL) { b = new CIndicatorBucket(bt.id_spec_key()); m_buckets_bars.Add(b); }
      b.add(ind); _add_global(ind);
   }
   void register_indicator_for_ticks(string sym, CIndicator* ind) {
      CIndicatorBucket *b = _get_bucket(m_buckets_ticks, sym);
      if(b == NULL) { b = new CIndicatorBucket(sym); m_buckets_ticks.Add(b); }
      b.add(ind); _add_global(ind);
   }
   void addindicatorMTF(CIndicator *ind, const STFSelection &selection) {
      int count = 0;
      if(selection.use_m1) count++;
      if(selection.use_m5) count++;
      if(selection.use_m15) count++;
      if(selection.use_h1) count++;
      if(selection.use_h4) count++;
      if(selection.use_d1) count++;

      if(!ind.is_MTF() && count > 1) {
         Alert(StringFormat("Actor ERROR: Registering non-MTF indicator '%s' to %d TFs! Data pollution will occur.", ind.name(), count));
      }

      if(selection.use_m1)  { BarType bt(_Symbol, PERIOD_M1);  register_indicator_for_bars(bt, ind); }
      if(selection.use_m5)  { BarType bt(_Symbol, PERIOD_M5);  register_indicator_for_bars(bt, ind); }
      if(selection.use_m15) { BarType bt(_Symbol, PERIOD_M15); register_indicator_for_bars(bt, ind); }
      if(selection.use_h1)  { BarType bt(_Symbol, PERIOD_H1);  register_indicator_for_bars(bt, ind); }
      if(selection.use_h4)  { BarType bt(_Symbol, PERIOD_H4);  register_indicator_for_bars(bt, ind); }
      if(selection.use_d1)  { BarType bt(_Symbol, PERIOD_D1);  register_indicator_for_bars(bt, ind); }
   }
   void subscribe_bars(string symbol, ENUM_TIMEFRAMES period = PERIOD_CURRENT) { 
      ENUM_TIMEFRAMES tf = (period == PERIOD_CURRENT) ? m_timeframe : period;
      MessageBus::GetInstance().subscribe(TopicBars(symbol, tf), GetPointer(this)); 
   }
   void subscribe_ticks(string symbol) { 
      MessageBus::GetInstance().subscribe(TopicTicks(symbol), GetPointer(this)); 
   }
   void subscribe_bundle_complete(string symbol) { 
      MessageBus::GetInstance().subscribe(TopicBundleComplete(symbol), GetPointer(this)); 
   }
   void request_bars(BarType &bt, int limit) {
      // Generate unique request ID using pointer
      string req_id = StringFormat("%p", GetPointer(this));
      
      // Subscribe to unique topic FIRST
      string topic = TopicBarsRequest(bt.symbol, (ENUM_TIMEFRAMES)bt.timeframe, req_id);
      MessageBus::GetInstance().subscribe(topic, GetPointer(this));
      
      BarRequest req; 
      req.symbol = bt.symbol; 
      req.timeframe = bt.timeframe; 
      req.start_time = 0; 
      req.end_time = 0;
      req.request_id = req_id; // Set ID
      
      MessageBus::GetInstance().publish(TOPIC_INTERNAL_REQ, new CBarRequest(req), (double)limit);
   }
   void request_bars(BarType &bt, datetime start, datetime end) {
      string req_id = StringFormat("%p", GetPointer(this));
      string topic = TopicBarsRequest(bt.symbol, (ENUM_TIMEFRAMES)bt.timeframe, req_id);
      MessageBus::GetInstance().subscribe(topic, GetPointer(this));
      
      BarRequest req; 
      req.symbol = bt.symbol; 
      req.timeframe = bt.timeframe; 
      req.start_time = (long)start; 
      req.end_time = (long)end;
      req.request_id = req_id;
      
      MessageBus::GetInstance().publish(TOPIC_INTERNAL_REQ, new CBarRequest(req), 0.0);
   }

   virtual void on_start() {}
   virtual void on_stop() {}
   virtual void on_dispose() {}
   virtual void on_reset() { for(int i=0; i<ArraySize(m_all_indicators); i++) m_all_indicators[i].reset(); }
   virtual void on_fault() {}

   virtual void on_message(const Message &msg) override {
      if(IsBarTopic(msg.topic)) {
         // PrintFormat("Actor %s: Received bar topic %s", m_actor_id, msg.topic);
         CBar *b_obj = (CBar*)msg.data; if(CheckPointer(b_obj) != POINTER_INVALID) handle_bar(b_obj.data, msg.historical, msg.sender_id);
      } else if(IsTickTopic(msg.topic)) {
         CTick *t_obj = (CTick*)msg.data; if(CheckPointer(t_obj) != POINTER_INVALID) handle_tick_internal(t_obj.data, t_obj.symbol);
      } else if(IsBundleCompleteTopic(msg.topic)) {
         datetime t = (datetime)msg.value;
         on_bundle_complete(t, msg.historical);
      }
   }
    void handle_bar(const Bar &bar, bool historical, string sender_id = "") override {
      CIndicatorBucket *b = _get_bucket(m_buckets_bars, bar.bar_type.id_spec_key());
      if(b != NULL) for(int i=0; i<ArraySize(b.m_indicators); i++) b.m_indicators[i].handle_bar(bar);
      for(int i=0; i<ArraySize(m_bar_observers); i++) m_bar_observers[i].on_bar(bar);
      if(historical) on_historical_data(bar, sender_id); else on_bar(bar);
   }
   void handle_tick_internal(const MqlTick &tick, string symbol) {
      CIndicatorBucket *bt = _get_bucket(m_buckets_ticks, symbol);
      if(bt != NULL) for(int i=0; i<ArraySize(bt.m_indicators); i++) bt.m_indicators[i].handle_tick(tick);
      on_tick(tick);
   }
   virtual void on_tick(const MqlTick &tick) {}
   virtual void on_bar(const Bar &bar) =0;
   virtual void on_historical_data(const Bar &bar, string sender_id = "")=0;
   virtual void on_bundle_complete(datetime time, bool historical) {}
};

#define CActor Actor
#endif




/**
 * Base class for all indicators.
 * Implements the "Template Method" pattern for update flow control
 * and the "Observer" pattern for visualization.
 */
class CIndicator : public CObject
{


public:
   CIndicator() {}
   virtual ~CIndicator() {}

   // --- Template Methods (Infrastructure: Do Not Override) ---

   /**
    * Handles a new bar event.
    * 1. Calls user logic (on_bar).
    * 2. Notifies visualizers.


   // --- Visualization Registration (Type-Safe) ---

   /**
    * Registers a visualizer for this indicator.
    * T: The concrete Indicator type (e.g. CRSI).
    * V: The concrete Visualizer type (must implement IVisualizerT<T>).
    */
 


   // --- Virtual Logic Methods (User: Override These) ---
   
   virtual void handle_bar(const Bar &bar) {}
   virtual void handle_tick(const MqlTick &tick) {}

 

public:
   // --- Common Properties (Must be const for Visualizer access) ---
   
   virtual void      reset() = 0;
   virtual bool      has_inputs() const{return false;};
   virtual bool      initialized() const {return false;};
   virtual string    name() const{return "no_name";};
   virtual double    value()const{return 0;};
   virtual bool      is_MTF() const { return false; }
};
//+------------------------------------------------------------------+
