//+------------------------------------------------------------------+
//|                                                       Trader.mqh |
//+------------------------------------------------------------------+
#property once
#include <Object.mqh>
#include <Arrays\ArrayObj.mqh>
#include "actor.mqh"
#include "MarketData_Backfill.mqh"

class Trader
{
private:
   CArrayObj*        m_actors;
   CArrayObj*        m_market_datas;
   string            m_symbol;
   bool              m_diagnostic_mode;
   long              m_last_sync_time;

public:
   Trader(ENUM_TIMEFRAMES period = PERIOD_CURRENT)
   {
      m_actors = new CArrayObj();
      m_actors.FreeMode(true);
      m_market_datas = new CArrayObj();
      m_market_datas.FreeMode(true);
      m_symbol = _Symbol;
      m_diagnostic_mode = false;
      m_last_sync_time = 0;
      ENUM_TIMEFRAMES default_period = (period == PERIOD_CURRENT) ? _Period : period;
      add_bar_type(default_period);
   }

   ~Trader()
   {
      if(CheckPointer(m_market_datas) == POINTER_DYNAMIC) delete m_market_datas;
      if(CheckPointer(m_actors) == POINTER_DYNAMIC) delete m_actors;
   }

   void add_bar_type(ENUM_TIMEFRAMES period)
   {
      for(int i = 0; i < m_market_datas.Total(); i++)
      {
         CMarketDataBackfill* md = (CMarketDataBackfill*)m_market_datas.At(i);
         if(md.get_period() == period) return;
      }
      m_market_datas.Add(new CMarketDataBackfill(m_symbol, period));
   }

   void add_actor(Actor* actor)
   {
      if(actor == NULL) return;
      m_actors.Add(actor);
   }

   void set_diagnostic_mode(bool enable) { m_diagnostic_mode = enable; }

   void handle_tick()
   {
      MqlTick tick;
      if(!SymbolInfoTick(m_symbol, tick)) return;
      
      static bool s_all_ready = false;
      if(!s_all_ready) {
         if(CheckReadiness()) s_all_ready = true;
      }

      MessageBus *bus = MessageBus::GetInstance();
      
      // Standardized Tick Delivery
      if(bus != NULL)
      {
         // Publish consistent CTick object to data.ticks.<symbol>
         bus.publish("data.ticks." + m_symbol, new CTick(tick, m_symbol), 0, "Trader");
      }
      
      for(int i = 0; i < m_market_datas.Total(); i++)
      {
         CMarketDataBackfill* md = (CMarketDataBackfill*)m_market_datas.At(i);
         Bar* finalized_bar = NULL;
         int safety_counter = 0;
         while((finalized_bar = md.update(tick)) != NULL && safety_counter++ < 1000)
         {
            if(bus != NULL)
            {
               string topic = StringFormat("data.bars.%s.%s", m_symbol, EnumToString(md.get_period()));
               bus.publish(topic, new CBar(*finalized_bar), 0, "Trader", md.is_last_bar_historical());
            }
         }
      }
      
      for(int i = 0; i < m_actors.Total(); i++)
      {
         Actor* actor = (Actor*)m_actors.At(i);
         if(CheckPointer(actor) != POINTER_INVALID) actor.on_tick(tick);
      }
   }

   void start()
   {
      Print("Trader: Starting engine execution...");
      for(int i = 0; i < m_actors.Total(); i++)
      {
         Actor* actor = (Actor*)m_actors.At(i);
         if(CheckPointer(actor) != POINTER_INVALID) actor.on_start();
      }
      CheckReadiness();
   }

   bool CheckReadiness()
   {
      bool all_ready = true;
      static bool last_status_all_ready = false;
      
      string report = "";
      for(int i = 0; i < m_market_datas.Total(); i++)
      {
         CMarketDataBackfill* md = (CMarketDataBackfill*)m_market_datas.At(i);
         bool synced = md.is_synced();
         if(!synced) all_ready = false;
         
         report += StringFormat("[%s:%s]", EnumToString(md.get_period()), synced ? "READY" : "WAITING");
      }
      
      if(all_ready != last_status_all_ready || !all_ready)
      {
         PrintFormat("Trader: Status Update -> %s", report);
         if(all_ready) Print("Trader: >>> ALL SYSTEMS READY <<<");
      }
      
      last_status_all_ready = all_ready;
      return all_ready;
   }

   void set_simulation_offset(ENUM_TIMEFRAMES period, int offset_seconds)
   {
      for(int i = 0; i < m_market_datas.Total(); i++)
      {
         CMarketDataBackfill* md = (CMarketDataBackfill*)m_market_datas.At(i);
         if(md.get_period() == period) { md.SetSimulationOffset(offset_seconds); return; }
      }
   }
};
