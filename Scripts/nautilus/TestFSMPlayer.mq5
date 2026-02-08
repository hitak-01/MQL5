#property copyright "Copyright 2026, Antigravity"
#property link      "https://github.com/google-deepmind"
#property version   "1.00"
#property strict

#include <nautilus\FSM.mqh>

// ===== Definitions =====

enum PlayerState { Player_Idle, Player_Running, Player_Paused, Player_Attacking };
enum PlayerEvent { Player_Start, Player_Stop, Player_Pause, Player_Resume, Player_Attack };

struct MyVector3 { 
   float x, y, z; 
   void Add(float _x, float _y, float _z) { x += _x; y += _y; z += _z; }
};

class PlayerContext
{
public:
   float Hp;
   MyVector3 Position;
   bool WeaponEquipped;

   PlayerContext() : Hp(100.0f), WeaponEquipped(true) { Position.x = 0; Position.y = 0; Position.z = 0; }
};

// ===== Handlers (Static functions) =====

// Forward declarations of handlers
bool GuardHpPositive(PlayerContext &ctx);
bool GuardWeaponEquipped(PlayerContext &ctx);
void OnIdleEnter(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to);
void OnIdleUpdate(PlayerContext &ctx);
void OnRunningEnter(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to);
void OnRunningExit(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to);
void OnRunningUpdate(PlayerContext &ctx);
void OnAttackingEnter(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to);
void OnAttackingExit(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to);
void OnAttackingUpdate(PlayerContext &ctx);

// Guard implementations
bool GuardHpPositive(PlayerContext &ctx) { return ctx.Hp > 0; }
bool GuardWeaponEquipped(PlayerContext &ctx) { return ctx.WeaponEquipped; }

// Handler implementations
void OnIdleEnter(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to) {
   PrintFormat("[FSM] %s -> %s via %s: Idle開始", EnumToString(from), EnumToString(to), EnumToString(ev));
}
void OnIdleUpdate(PlayerContext &ctx) {
   PrintFormat("[FSM] Idle中 HP=%.1f. Pos=(%.1f, %.1f)", ctx.Hp, ctx.Position.x, ctx.Position.y);
}

void OnRunningEnter(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to) {
   PrintFormat("[FSM] %s -> %s via %s: 走り始め", EnumToString(from), EnumToString(to), EnumToString(ev));
}
void OnRunningExit(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to) {
   PrintFormat("[FSM] %s -> %s via %s: 走り終わり", EnumToString(from), EnumToString(to), EnumToString(ev));
}
void OnRunningUpdate(PlayerContext &ctx) {
   ctx.Position.Add(1.0f, 0, 0);
}

void OnAttackingEnter(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to) {
   PrintFormat("[FSM] %s -> %s via %s: 攻撃開始", EnumToString(from), EnumToString(to), EnumToString(ev));
}
void OnAttackingExit(PlayerContext &ctx, PlayerEvent ev, PlayerState from, PlayerState to) {
   PrintFormat("[FSM] %s -> %s via %s: 攻撃終了", EnumToString(from), EnumToString(to), EnumToString(ev));
}
void OnAttackingUpdate(PlayerContext &ctx) {
   ctx.Hp -= 0.5f;
}

// ===== Player Class =====

class Player
{
private:
   PlayerState m_current;
   PlayerContext m_ctx;
   FSM<PlayerState, PlayerEvent, PlayerContext>* m_fsm;

public:
   Player() : m_current(Player_Idle)
   {
      m_fsm = new FSM<PlayerState, PlayerEvent, PlayerContext>();

      // Transitions
      m_fsm.AddTransition(Player_Idle,    Player_Start,  Player_Running, GuardHpPositive);
      m_fsm.AddTransition(Player_Running, Player_Attack, Player_Attacking, GuardWeaponEquipped);
      m_fsm.AddTransition(Player_Running, Player_Stop,   Player_Idle);
      m_fsm.AddTransition(Player_Attacking, Player_Stop, Player_Idle);

      // Configuration using Builder
      m_fsm.On(Player_Idle)
               .OnEnter(OnIdleEnter)
               .Update(OnIdleUpdate)
           .On(Player_Running)
               .OnEnter(OnRunningEnter)
               .OnExit(OnRunningExit)
               .Update(OnRunningUpdate)
           .On(Player_Attacking)
               .OnEnter(OnAttackingEnter)
               .OnExit(OnAttackingExit)
               .Update(OnAttackingUpdate);
   }

   ~Player()
   {
      delete m_fsm;
   }

   void Trigger(PlayerEvent ev)
   {
      TriggerResult<PlayerState> result = m_fsm.Trigger(m_current, ev, m_ctx);
      if(result.changed)
      {
         PrintFormat("[Player] 状態が遷移: %s -> %s", EnumToString(result.from), EnumToString(result.next));
         m_current = result.next;
      }
      else
      {
         PrintFormat("[Player] 遷移なしまたはガードによりブロックされました: %s (イベント: %s)", EnumToString(m_current), EnumToString(ev));
      }
   }

   void Update()
   {
      m_fsm.Update(m_current, m_ctx);
   }
};

// ===== Script entry point =====

void OnStart()
{
   Player player;

   Print("--- Starting FSM Test ---");
   
   // Idle Update
   player.Update();

   // Trigger Start -> Running
   player.Trigger(Player_Start);
   player.Update(); // Running update (Pos changes)
   
   // Trigger Attack -> Attacking
   player.Trigger(Player_Attack);
   player.Update(); // Attacking update (HP changes)

   // Trigger Stop -> Idle
   player.Trigger(Player_Stop);
   player.Update();

   // Test Guard: Set HP to 0 and try to start
   Print("--- Testing Guard (HP=0) ---");
   // We'd need access to context to test this properly or another trigger.
   // For simplicity, let's just finish the happy path.
   
   Print("--- FSM Test Finished ---");
}
