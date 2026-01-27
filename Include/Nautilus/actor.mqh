//+------------------------------------------------------------------+
//|                                                actor.mqh         |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#include "core.mqh"
#include "observer.mqh"
#include <Object.mqh>
#include <Arrays\ArrayObj.mqh>

/**
 * MessageBus (Singleton)
 * 1-to-1 Parity with Nautilus Trader MessageBus.
 */
class MessageBus
{
private:
   IMessageHandler* m_handlers[];
   string           m_topics[];

   MessageBus() {}
   
public:
   static MessageBus* GetInstance()
   {
      static MessageBus* inst = NULL;
      if(inst == NULL) inst = new MessageBus();
      return inst;
   }

   static void ReleaseInstance()
   {
      static MessageBus* inst = GetInstance();
      if(CheckPointer(inst) == POINTER_DYNAMIC)
      {
         inst.clear();
         delete inst;
      }
   }

   void subscribe(string topic, IMessageHandler* handler)
   {
      int s = ArraySize(m_handlers);
      for(int i=0; i<s; i++) if(m_handlers[i] == handler && m_topics[i] == topic) return;
      ArrayResize(m_handlers, s+1);
      ArrayResize(m_topics, s+1);
      m_handlers[s] = handler;
      m_topics[s] = topic;
   }

   void publish(string topic, CObject* data, double value = 0, string sender_id = "", bool historical = false)
   {
      Message msg;
      msg.topic = topic;
      msg.data = data;
      msg.value = value;
      msg.sender_id = sender_id;
      msg.timestamp = TimeCurrent();
      msg.historical = historical;

      int s = ArraySize(m_handlers);
      for(int i=0; i<s; i++)
      {
         if(m_topics[i] == "" || m_topics[i] == topic)
         {
            if(CheckPointer(m_handlers[i]) != POINTER_INVALID)
               m_handlers[i].on_message(msg);
         }
      }

      // Cleanup dynamic data
      if(CheckPointer(data) == POINTER_DYNAMIC) delete data;
   }
   
   void clear() 
   { 
      ArrayFree(m_handlers); 
      ArrayFree(m_topics);
   }
};

// Unique ID counter
int g_actor_uid_counter = 0;

/**
 * CIndicatorBucket
 * Helper to group indicators by BarType (Symbol + Timeframe).
 */
class CIndicatorBucket : public CObject
{
public:
   BarType           m_bt;
   CIndicator*       m_indicators[];
   
   CIndicatorBucket(const BarType &bt) { m_bt = bt; }
   ~CIndicatorBucket() { ArrayFree(m_indicators); }
   
   void add(CIndicator *ind)
   {
      int s = ArraySize(m_indicators);
      for(int i=0; i<s; i++) if(m_indicators[i] == ind) return;
      ArrayResize(m_indicators, s+1);
      m_indicators[s] = ind;
   }
};

/**
 * Actor
 * 1-to-1 Parity with Nautilus Trader Actor.
 */
class Actor : public IBarReceiver
{
protected:
   string            m_actor_id;
   ENUM_TIMEFRAMES   m_timeframe;

   CArrayObj         m_indicator_buckets; 
   IBarObserver*     m_bar_observers[];

public:
                     Actor(string name, ENUM_TIMEFRAMES tf = PERIOD_CURRENT) 
                     {
                        m_actor_id = StringFormat("%s#%d", name, ++g_actor_uid_counter);
                        m_timeframe = tf;
                     }
   virtual          ~Actor() 
                     { 
                        m_indicator_buckets.Clear();
                        ArrayFree(m_bar_observers); 
                     }

   string            id() const { return m_actor_id; }

   void subscribe_bars(string symbol, ENUM_TIMEFRAMES period = PERIOD_CURRENT) 
   { 
      ENUM_TIMEFRAMES tf = (period == PERIOD_CURRENT) ? m_timeframe : period;
      string topic = StringFormat("data.bars.%s.%s", symbol, EnumToString(tf));
      MessageBus::GetInstance().subscribe(topic, GetPointer(this)); 
   }

   void subscribe_ticks(string symbol) 
   { 
      string topic = "data.ticks." + symbol;
      MessageBus::GetInstance().subscribe(topic, GetPointer(this)); 
   }

   void register_indicator_for_quote_ticks(string symbol, CIndicator *ind) 
   { 
      // For now, register in first bucket (simplified)
      BarType bt(symbol, m_timeframe);
      register_indicator_for_bars(bt, ind);
   }

   void request_bars(const BarType &bt, int limit)
   {
      BarRequest req;
      req.symbol = bt.symbol;
      req.timeframe = bt.timeframe; 
      req.start_time = 0;
      req.end_time = 0;
      
      CBarRequest *data = new CBarRequest(req);
      MessageBus::GetInstance().publish("internal.request.bars", data, (double)limit, m_actor_id);
   }

   // --- Lifecycle Handlers (Nautilus Parity) ---
   
   virtual void on_start() {}
   virtual void on_stop() {}
   virtual void on_resume() {}
   virtual void on_reset() 
   { 
      for(int i=0; i<m_indicator_buckets.Total(); i++)
      {
         CIndicatorBucket *bucket = (CIndicatorBucket*)m_indicator_buckets.At(i);
         for(int j=0; j<ArraySize(bucket.m_indicators); j++) bucket.m_indicators[j].reset();
      }
   }
   virtual void on_dispose() {}
   virtual void on_degrade() {}
   virtual void on_fault() {}

   // --- Interface Bridges (System methods, do not override) ---

   virtual void on_message(const Message &msg) override
   {
         // 1. Handle Bars (Standard)
         if(StringFind(msg.topic, "data.bars.") == 0)
         {
            CBar *b = (CBar*)msg.data;
            if(CheckPointer(b) != POINTER_INVALID) 
               handle_bar(GetPointer(b.data), msg.historical);
            else
               PrintFormat("[Actor] CRITICAL: Invalid CBar pointer in on_message. Topic: %s", msg.topic);
         }
         // 2. Handle Quotes (Nautilus Parity - Real-time indicator updates)
         else if(StringFind(msg.topic, "data.quotes.") == 0)
         {
            MqlTick tick;
            tick.bid = msg.value; // Simple protocol: value carries price
            tick.time = msg.timestamp;
            handle_quote_tick(tick);
            on_tick(tick); // Call generic on_tick for user code
         }
         // 3. Handle Trades (Nautilus Parity - Real-time indicator updates)
         else if(StringFind(msg.topic, "data.trades.") == 0)
         {
            MqlTick tick;
            tick.last = msg.value;
            tick.time = msg.timestamp;
            handle_trade_tick(tick);
            on_tick(tick); // Call generic on_tick for user code
         }
   }

   /**
    * Internal: Fixed dispatcher for bar data.
    * Mirrored from Nautilus Trader actor.pyx (line 4030).
    */
   void handle_bar(const Bar *bar, bool historical) override
   {
      if(bar == NULL) return;

      // 1. Update indicators FIRST (Nautilus Parity)
      CIndicatorBucket *bucket = _get_bucket(bar.bar_type);
      if(bucket != NULL)
      {
         _handle_indicators_for_bar(bucket.m_indicators, *bar);
      }
      
      // 2. Observer updates
      for(int i=0; i<ArraySize(m_bar_observers); i++) m_bar_observers[i].on_bar(*bar);
      
      // 3. User Hook Dispatch
      if(historical) 
         on_historical_data(*bar);
      else
         on_bar(*bar);
   }

   /**
    * Internal: Dispatcher for quote data.
    * Automatically updates all registered indicators.
    */
   void handle_quote_tick(const MqlTick &tick)
   {
      for(int i=0; i<m_indicator_buckets.Total(); i++)
      {
         CIndicatorBucket *bucket = (CIndicatorBucket*)m_indicator_buckets.At(i);
         _handle_indicators_for_quote(bucket.m_indicators, tick);
      }
      on_quote_tick(tick);
   }

   /**
    * Internal: Dispatcher for trade data.
    * Automatically updates all registered indicators.
    */
   void handle_trade_tick(const MqlTick &tick)
   {
      for(int i=0; i<m_indicator_buckets.Total(); i++)
      {
         CIndicatorBucket *bucket = (CIndicatorBucket*)m_indicator_buckets.At(i);
         _handle_indicators_for_trade(bucket.m_indicators, tick);
      }
      on_trade_tick(tick);
   }

   // --- User Application Hooks (Override these) ---
   virtual void on_tick(const MqlTick &tick) {}
   virtual void on_bar(const Bar &bar) {}
   virtual void on_historical_data(const Bar &bar) {}
   virtual void on_quote_tick(const MqlTick &tick) {}
   virtual void on_trade_tick(const MqlTick &tick) {}


   // --- Registry ---
   void register_indicator_for_bars(BarType &bt, CIndicator *ind) 
   { 
      CIndicatorBucket *bucket = _get_bucket(bt);
      if(bucket == NULL)
      {
         bucket = new CIndicatorBucket(bt);
         m_indicator_buckets.Add(bucket);
      }
      bucket.add(ind);
   }
   
   void register_bar_observer(IBarObserver *obs) { int s=ArraySize(m_bar_observers); ArrayResize(m_bar_observers,s+1); m_bar_observers[s]=obs; }

protected:
   CIndicatorBucket* _get_bucket(const BarType &bt)
   {
      for(int i=0; i<m_indicator_buckets.Total(); i++)
      {
         CIndicatorBucket *b = (CIndicatorBucket*)m_indicator_buckets.At(i);
         if(b.m_bt.symbol == bt.symbol && b.m_bt.spec.spec == bt.spec.spec) return b;
      }
      return NULL;
   }

   void _handle_indicators_for_bar(CIndicator* &list[], const Bar &bar) { for(int i=0; i<ArraySize(list); i++) if(CheckPointer(list[i])!=POINTER_INVALID) list[i].handle_bar(bar); }
   void _handle_indicators_for_quote(CIndicator* &list[], const MqlTick &tick) { for(int i=0; i<ArraySize(list); i++) if(CheckPointer(list[i])!=POINTER_INVALID) list[i].handle_quote_tick(tick); }
   void _handle_indicators_for_trade(CIndicator* &list[], const MqlTick &tick) { for(int i=0; i<ArraySize(list); i++) if(CheckPointer(list[i])!=POINTER_INVALID) list[i].handle_trade_tick(tick); }
};

#define CActor Actor
//+------------------------------------------------------------------+
