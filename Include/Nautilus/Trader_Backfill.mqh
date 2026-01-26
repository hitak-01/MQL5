//+------------------------------------------------------------------+
//|                                                       Trader.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+

#include <Object.mqh>
#include <Arrays\ArrayObj.mqh>
#include "actor.mqh"
#include "MarketData_Backfill.mqh"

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
         CMarketDataBackfill* md = (CMarketDataBackfill*)m_market_datas.At(i);
         if(md.get_period() == period) return;
      }
      m_market_datas.Add(new CMarketDataBackfill(m_symbol, period));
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
    * TEST ONLY: Set simulation offset for all market data feeds.
    */
   void set_simulation_offset(int offset_seconds)
   {
      for(int i = 0; i < m_market_datas.Total(); i++)
      {
         CMarketDataBackfill* md = (CMarketDataBackfill*)m_market_datas.At(i);
         md.SetSimulationOffset(offset_seconds);
      }
   }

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
         CMarketDataBackfill* md = (CMarketDataBackfill*)m_market_datas.At(i);
         
         Bar* finalized_bar = NULL;
         int safety_counter = 0;
         while((finalized_bar = md.update(tick)) != NULL && safety_counter < 1000)
         {
            string topic = StringFormat("data.bars.%s.%s", m_symbol, EnumToString(md.get_period()));
            bool is_hist = md.is_last_bar_historical();
            MessageBus::GetInstance().publish(topic, new CBar(*finalized_bar), 0, "Trader", is_hist);
            safety_counter++;
            
            if(m_diagnostic_mode)
               PrintFormat("[Trader] Delivered bar %d for TF %s, ptr: %p, Time: %s", 
                           safety_counter, EnumToString(md.get_period()), finalized_bar, TimeToString((datetime)finalized_bar.ts_event));
         }
         
         if(m_diagnostic_mode && safety_counter > 0)
            PrintFormat("[Trader] Finished delivery for TF %s, Total: %d bars", EnumToString(md.get_period()), safety_counter);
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
      for(int i = 0; i < m_actors.Total(); i++)
      {
         Actor* actor = (Actor*)m_actors.At(i);
         if(CheckPointer(actor) != POINTER_INVALID)
         {
            actor.on_start();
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
