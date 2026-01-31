#property copyright "Copyright 2026, Antigravity"
#property link      "https://github.com/google-deepmind"
#property strict

// ===== Types =====

template<typename TState>
struct TriggerResult
{
   TState next;
   bool changed;
   TState from;

   TriggerResult() : changed(false) {}
   TriggerResult(TState _next, bool _changed, TState _from) 
      : next(_next), changed(_changed), from(_from) {}
};

// ===== FSM Class =====

template<typename TState, typename TEvent, typename TContext>
class FSM
{
public:
   typedef void (*TransitionHandler)(TContext&, TEvent, TState, TState);
   typedef void (*UpdateHandler)(TContext&);
   typedef bool (*GuardHandler)(TContext&);

private:
   // Transition storage: using arrays for simplicity and MQL5 compatibility
   long           m_transKeys[];
   TState         m_transNexts[];
   GuardHandler   m_transGuards[];

   // Handler storage
   TState            m_enterStates[];
   TransitionHandler m_enterHandlers[];
   
   TState            m_exitStates[];
   TransitionHandler m_exitHandlers[];
   
   TState            m_updateStates[];
   UpdateHandler     m_updateHandlers[];

   // Helper to combine state and event into a unique key
   long GetKey(TState state, TEvent ev) const { return ((long)state << 32) | (long)ev; }

public:
   // Builder pattern
   class StateBuilder
   {
   private:
      FSM<TState, TEvent, TContext>* _fsm;
      TState _state;

   public:
      StateBuilder() : _fsm(NULL) {}
      void Set(FSM<TState, TEvent, TContext>* fsm, TState state) { _fsm = fsm; _state = state; }

      StateBuilder* OnEnter(TransitionHandler handler)
      {
         int size = ArraySize(_fsm.m_enterStates);
         ArrayResize(_fsm.m_enterStates, size + 1);
         ArrayResize(_fsm.m_enterHandlers, size + 1);
         _fsm.m_enterStates[size] = _state;
         _fsm.m_enterHandlers[size] = handler;
         return GetPointer(this);
      }

      StateBuilder* OnExit(TransitionHandler handler)
      {
         int size = ArraySize(_fsm.m_exitStates);
         ArrayResize(_fsm.m_exitStates, size + 1);
         ArrayResize(_fsm.m_exitHandlers, size + 1);
         _fsm.m_exitStates[size] = _state;
         _fsm.m_exitHandlers[size] = handler;
         return GetPointer(this);
      }

      StateBuilder* Update(UpdateHandler handler)
      {
         int size = ArraySize(_fsm.m_updateStates);
         ArrayResize(_fsm.m_updateStates, size + 1);
         ArrayResize(_fsm.m_updateHandlers, size + 1);
         _fsm.m_updateStates[size] = _state;
         _fsm.m_updateHandlers[size] = handler;
         return GetPointer(this);
      }

      StateBuilder* On(TState state)
      {
         return _fsm.On(state);
      }
   };

private:
   StateBuilder* _builder;

public:
   FSM() 
   {
      _builder = new StateBuilder();
   }

   ~FSM()
   {
      if(CheckPointer(_builder) == POINTER_DYNAMIC)
         delete _builder;
   }

   // Add transition to the map
   void AddTransition(TState current, TEvent ev, TState next, GuardHandler guard = NULL)
   {
      long key = GetKey(current, ev);
      int size = ArraySize(m_transKeys);
      ArrayResize(m_transKeys, size + 1);
      ArrayResize(m_transNexts, size + 1);
      ArrayResize(m_transGuards, size + 1);
      m_transKeys[size] = key;
      m_transNexts[size] = next;
      m_transGuards[size] = guard;
   }

   // Entry point for builder
   StateBuilder* On(TState state)
   {
      _builder.Set(GetPointer(this), state);
      return _builder;
   }

   // Trigger transition
   TriggerResult<TState> Trigger(TState current, TEvent ev, TContext &ctx)
   {
      long key = GetKey(current, ev);
      int transIndex = -1;
      int transSize = ArraySize(m_transKeys);
      
      for(int i = 0; i < transSize; i++) {
         if(m_transKeys[i] == key) { transIndex = i; break; }
      }

      if(transIndex == -1)
      {
         TriggerResult<TState> res(current, false, current);
         return res;
      }

      // Guard check
      GuardHandler guard = m_transGuards[transIndex];
      if(guard != NULL && !guard(ctx))
      {
         TriggerResult<TState> res(current, false, current);
         return res;
      }

      TState next = m_transNexts[transIndex];

      // Execute handlers
      // Exit handler
      int exitSize = ArraySize(m_exitStates);
      for(int i = 0; i < exitSize; i++) {
         if(m_exitStates[i] == current) {
            TransitionHandler h = m_exitHandlers[i];
            if(h != NULL) h(ctx, ev, current, next);
         }
      }

      // Enter handler
      int enterSize = ArraySize(m_enterStates);
      for(int i = 0; i < enterSize; i++) {
         if(m_enterStates[i] == next) {
            TransitionHandler h = m_enterHandlers[i];
            if(h != NULL) h(ctx, ev, current, next);
         }
      }

      TriggerResult<TState> res2(next, true, current);
      return res2;
   }

   // Update
   void Update(TState current, TContext &ctx)
   {
      int updateSize = ArraySize(m_updateStates);
      for(int i = 0; i < updateSize; i++) {
         if(m_updateStates[i] == current) {
            UpdateHandler h = m_updateHandlers[i];
            if(h != NULL) h(ctx);
         }
      }
   }
};
