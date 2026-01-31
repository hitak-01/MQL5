#ifndef __FSM_PLAYER_MQH__
#define __FSM_PLAYER_MQH__

#property copyright "Copyright 2026, Antigravity"
#property link      "https://github.com/google-deepmind"
#property strict

#include "FSM.mqh"

/**
 * @class CFSMPlayer
 * @brief Template-based base class for FSM-driven entities.
 * 
 * @tparam TState The enum type for states.
 * @tparam TEvent The enum type for events.
 * @tparam TContext The class/struct type for context data.
 */
template<typename TState, typename TEvent, typename TContext>
class CFSMPlayer
{
protected:
   TState         m_current;
   TContext       m_ctx;
   FSM<TState, TEvent, TContext>* m_fsm;

   typedef bool (*TGuardHandler)(TContext&);
   typedef void (*TTransitionHandler)(TContext&, TEvent, TState, TState);

public:
   CFSMPlayer(TState initialState)
   {
      m_current = initialState;
      m_fsm = new FSM<TState, TEvent, TContext>();
   }

   virtual ~CFSMPlayer()
   {
      if(CheckPointer(m_fsm) == POINTER_DYNAMIC)
         delete m_fsm;
   }

   // --- FSM API Shortcuts ---

   /**
    * @brief Starts configuration for a specific state.
    */
   FSM<TState, TEvent, TContext>::StateBuilder* State(TState state)
   {
      return m_fsm.On(state);
   }

   /**
    * @brief Adds a transition between states.
    */
   void AddTransition(TState current, TEvent ev, TState next, TGuardHandler guard = NULL)
   {
      m_fsm.AddTransition(current, ev, next, guard);
   }

   // --- Execution ---

   /**
    * @brief Triggers an event and handles state transition.
    */
   virtual void Trigger(TEvent ev)
   {
      TriggerResult<TState> result = m_fsm.Trigger(m_current, ev, m_ctx);
      if(result.changed)
      {
         m_current = result.next;
      }
   }

   /**
    * @brief Performs the update logic for the current state.
    */
   virtual void Update()
   {
      m_fsm.Update(m_current, m_ctx);
   }

   // --- Getters ---

   TState CurrentState() { return m_current; }
   TContext* GetContext() { return GetPointer(m_ctx); }
};

#endif // __FSM_PLAYER_MQH__
