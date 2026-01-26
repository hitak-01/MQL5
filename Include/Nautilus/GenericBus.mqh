//+------------------------------------------------------------------+
//|                                                   GenericBus.mqh |
//|                                  Copyright 2026, Antigravity AI  |
//|                                             https://google.com   |
//+------------------------------------------------------------------+
#property once

/**
 * Interface that must be implemented by any class wishing to listen
 * to events of type T.
 */
template<typename _EventT>
interface IEventHandler
{
   void on_event(const _EventT &evt);
};

/**
 * CBus is a static, template-based message bus.
 * Each type _EventT has its own independent list of subscribers.
 */
template<typename _EventT>
class CBus
{
private:
   static IEventHandler<_EventT>* m_handlers[];

public:
   /**
    * Subscribes a handler to events of type _EventT.
    */
   static void Sub(IEventHandler<_EventT>* handler)
   {
      int size = ArraySize(m_handlers);
      for(int i = 0; i < size; i++)
      {
         if(m_handlers[i] == handler) return; // Already subscribed
      }
      ArrayResize(m_handlers, size + 1);
      m_handlers[size] = handler;
   }

   /**
    * Unsubscribes a handler.
    */
   static void Unsub(IEventHandler<_EventT>* handler)
   {
      int size = ArraySize(m_handlers);
      for(int i = 0; i < size; i++)
      {
         if(m_handlers[i] == handler)
         {
            for(int j = i; j < size - 1; j++) m_handlers[j] = m_handlers[j+1];
            ArrayResize(m_handlers, size - 1);
            return;
         }
      }
   }

   /**
    * Publishes an event to all subscribers of type _EventT.
    */
   static void Raise(const _EventT &evt)
   {
      int size = ArraySize(m_handlers);
      for(int i = 0; i < size; i++)
      {
         if(CheckPointer(m_handlers[i]) != POINTER_INVALID)
         {
            m_handlers[i].on_event(evt);
         }
      }
   }

   /**
    * Clears all subscribers for type _EventT.
    * Call this in OnDeinit to prevent dangling pointers.
    */
   static void Clear()
   {
      ArrayFree(m_handlers);
   }
};

// Static member initialization
template<typename _EventT>
IEventHandler<_EventT>* CBus<_EventT>::m_handlers[];
