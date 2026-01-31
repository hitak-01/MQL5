#property copyright "Copyright 2026, Antigravity"
#property link      "https://github.com/google-deepmind"
#property version   "1.01"
#property strict

#include <nautilus\FSMPlayer.mqh>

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

bool GuardHpPositive(PlayerContext &ctx) { return ctx.Hp > 0; }
bool GuardWeaponEquipped(PlayerContext &ctx) { return ctx.WeaponEquipped; }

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

// ===== Refactored Player Class =====

class Player : public CFSMPlayer<PlayerState, PlayerEvent, PlayerContext>
{
public:
   Player() : CFSMPlayer<PlayerState, PlayerEvent, PlayerContext>(Player_Idle)
   {
      // Transitions
      AddTransition(Player_Idle,      Player_Start,  Player_Running,   GuardHpPositive);
      AddTransition(Player_Running,   Player_Attack, Player_Attacking, GuardWeaponEquipped);
      AddTransition(Player_Running,   Player_Stop,   Player_Idle);
      AddTransition(Player_Attacking, Player_Stop,   Player_Idle);

      // Configuration using Builder (via State() shortcut)
      State(Player_Idle)
               .OnEnter(OnIdleEnter)
               .Update(OnIdleUpdate);
      
      State(Player_Running)
               .OnEnter(OnRunningEnter)
               .OnExit(OnRunningExit)
               .Update(OnRunningUpdate);
               
      State(Player_Attacking)
               .OnEnter(OnAttackingEnter)
               .OnExit(OnAttackingExit)
               .Update(OnAttackingUpdate);
   }

   // Optional override for logging
   virtual void Trigger(PlayerEvent ev)
   {
      PlayerState from = this.m_current;
      CFSMPlayer<PlayerState, PlayerEvent, PlayerContext>::Trigger(ev);
      
      if(this.m_current != from)
         PrintFormat("[Player] 状態が遷移: %s -> %s", EnumToString(from), EnumToString(this.m_current));
      else
         PrintFormat("[Player] 遷移なしまたはガードによりブロックされました: %s (イベント: %s)", EnumToString(this.m_current), EnumToString(ev));
   }
};

// ===== Script entry point =====

void OnStart()
{
   Player player;

   Print("--- Starting FSM Test V2 (with base class) ---");
   
   player.Update();
   player.Trigger(Player_Start);
   player.Update();
   player.Trigger(Player_Attack);
   player.Update();
   player.Trigger(Player_Stop);
   player.Update();

   Print("--- FSM Test V2 Finished ---");
}
