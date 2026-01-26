//+------------------------------------------------------------------+
//|                                                       Trader.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property once
#include "actor.mqh"
#include "MarketData.mqh"
#include <Arrays\ArrayObj.mqh>

/**
 * Trader
 * Orchestrates multiple Actor instances and drives the data flow.
 * 1-to-1 Parity with Nautilus Trader Engine concepts.
 */
class Trader
{
private:
   CArrayObj*        m_actors;         // List of managed Actor instances
   CArrayObj*        m_market_datas;   // List of MarketData aggregators (MTF)
   string            m_symbol;
   bool              m_diagnostic_mode;
   long              m_last_sync_time;

public:
   /**
    * Constructor.
    */
   Trader(ENUM_TIMEFRAMES period = PERIOD_CURRENT)
   {
      m_actors = new CArrayObj();
      m_actors.FreeMode(true);
      
      m_market_datas = new CArrayObj();
      m_market_datas.FreeMode(true);
      
      m_symbol = _Symbol;
      m_diagnostic_mode = false;
      m_last_sync_time = 0;
      
      // Add default bar type (current chart period)
      ENUM_TIMEFRAMES default_period = (period == PERIOD_CURRENT) ? _Period : period;
      add_bar_type(default_period);
   }

   /**
    * Destructor.
    */
   ~Trader()
   {
      if(CheckPointer(m_market_datas) == POINTER_DYNAMIC) delete m_market_datas;
      if(CheckPointer(m_actors) == POINTER_DYNAMIC) delete m_actors;
   }

   /**
    * Adds a new timeframe (MarketData aggregator) to the engine.
    */
   void add_bar_type(ENUM_TIMEFRAMES period)
   {
      // Check if already exists
      for(int i = 0; i < m_market_datas.Total(); i++)
      {
         CMarketData* md = (CMarketData*)m_market_datas.At(i);
         if(md.get_period() == period) return;
      }
      m_market_datas.Add(new CMarketData(m_symbol, period));
   }

   /**
    * Add an Actor (Strategy) to the trader management.
    */
   void add_actor(Actor* actor)
   {
      if(actor == NULL) return;
      m_actors.Add(actor);
   }

   /**
    * Enable diagnostic logging.
    */
   void set_diagnostic_mode(bool enable) { m_diagnostic_mode = enable; }

   /**
    * Main entry point called from EA OnTick().
    * Pushes data to the MessageBus and triggers lifecycle methods.
    */
   void handle_tick()
   {
      MqlTick tick;
      if(!SymbolInfoTick(m_symbol, tick)) return;

      // 1. Publish Ticks/Quotes to MessageBus (Distributed Push)
      if(tick.last > 0)
         MessageBus::GetInstance().publish("data.trades." + m_symbol, NULL, tick.last, "Trader");
      
      MessageBus::GetInstance().publish("data.quotes." + m_symbol, NULL, tick.bid, "Trader");

      // 2. Update all Market Data aggregators (MTF)
      for(int i = 0; i < m_market_datas.Total(); i++)
      {
         CMarketData* md = (CMarketData*)m_market_datas.At(i);
         Bar* finalized_bar = md.update(tick);
         
         if(finalized_bar != NULL)
         {
            // Unique topic name: data.bars.SYMBOL.PERIOD (to avoid collisions)
            string topic = StringFormat("data.bars.%s.%s", m_symbol, EnumToString(md.get_period()));
            
            if(m_diagnostic_mode) PrintFormat("[Trader] Dispatching finalized bar for %s", topic);
            MessageBus::GetInstance().publish(topic, new CBar(*finalized_bar), 0, "Trader");
         }
      }

      // 3. Explicitly drive on_tick for all registered actors
      for(int i = 0; i < m_actors.Total(); i++)
      {
         Actor* actor = (Actor*)m_actors.At(i);
         if(CheckPointer(actor) != POINTER_INVALID) actor.on_tick(tick);
      }
   }


   /**
    * Lifecycle: Start all actors.
    */
   void start()
   {
      if(m_diagnostic_mode) PrintFormat("[Trader] Starting %d actors...", m_actors.Total());
      
      for(int i = 0; i < m_actors.Total(); i++)
      {
         Actor* actor = (Actor*)m_actors.At(i);
         if(CheckPointer(actor) != POINTER_INVALID)
         {
            actor.on_start();
            // Optional: Register them for initial warm-up data here if not handled by Actor itself
         }
      }
   }

   /**
    * Lifecycle: Stop all actors.
    */
   void stop()
   {
      for(int i = 0; i < m_actors.Total(); i++)
      {
         Actor* actor = (Actor*)m_actors.At(i);
         if(CheckPointer(actor) != POINTER_INVALID) actor.on_stop();
      }
   }

   /**
    * Lifecycle: Resource cleanup for all actors.
    */
   void dispose()
   {
      for(int i = 0; i < m_actors.Total(); i++)
      {
         Actor* actor = (Actor*)m_actors.At(i);
         if(CheckPointer(actor) != POINTER_INVALID) actor.on_dispose();
      }
   }
   
   /**
    * Global Fault Trigger.
    */
   void trigger_fault(string reason)
   {
      PrintFormat("[Trader] CRITICAL FAULT: %s", reason);
      for(int i = 0; i < m_actors.Total(); i++)
      {
         Actor* actor = (Actor*)m_actors.At(i);
         if(CheckPointer(actor) != POINTER_INVALID) actor.on_fault();
      }
   }
};
//+------------------------------------------------------------------+
