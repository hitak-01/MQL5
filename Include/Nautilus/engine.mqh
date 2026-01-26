//+------------------------------------------------------------------+
//|                                                       engine.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, Antigravity AI"
#property link      "https://google.com"
#property strict

#include "actor.mqh"

/**
 * CEngine acts as a central manager for multiple actors/strategies.
 * In MT5, this is often integrated into the EA's main event loop.
 */
class CEngine
{
private:
   CActor*           m_actors[];

public:
   CEngine() {}
   virtual ~CEngine() {}

   /**
    * Add an actor (strategy) to the engine and start it.
    */
   void add_actor(CActor* actor)
   {
      if(actor == NULL) return;
      int size = ArraySize(m_actors);
      ArrayResize(m_actors, size + 1);
      m_actors[size] = actor;

      // Automatically trigger on_start when added to engine (Nautilus Parity)
      actor.on_start();
   }

   /**
    * Stop all actors managed by the engine.
    */
   void deinit()
   {
      int count = ArraySize(m_actors);
      for(int i = 0; i < count; i++)
      {
         m_actors[i].on_stop();
      }
      ArrayFree(m_actors);
   }

   /**
    * Dispatch a bar update to all registered actors.
    */
   void update(Bar &bar)
   {
      int count = ArraySize(m_actors);
      for(int i = 0; i < count; i++)
      {
         m_actors[i].handle_bar(bar);
      }
   }
};
//+------------------------------------------------------------------+
