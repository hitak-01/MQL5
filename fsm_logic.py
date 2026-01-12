from enum import Enum, auto
from dataclasses import dataclass, field
from typing import Callable, Dict, Generic, TypeVar, NamedTuple, Optional, Any

# Generic TypeVars
TState = TypeVar('TState', bound=Enum)
TEvent = TypeVar('TEvent', bound=Enum)
TContext = TypeVar('TContext')

# ===== Minimal Vector3 for testing =====
@dataclass
class Vector3:
    x: float = 0.0
    y: float = 0.0
    z: float = 0.0

    def __add__(self, other):
        return Vector3(self.x + other.x, self.y + other.y, self.z + other.z)

    def __repr__(self):
        return f"Vector3(x={self.x}, y={self.y}, z={self.z})"

Vector3.Forward = Vector3(0, 0, 1)


# ===== Types =====
class TriggerResult(NamedTuple, Generic[TState]):
    next_state: TState
    changed: bool
    from_state: TState

@dataclass
class TransitionDef(Generic[TState, TContext]):
    next_state: TState
    guard: Optional[Callable[[TContext], bool]] = None

# ===== Handler Types =====
TransitionHandler = Callable[[TContext, TEvent, TState, TState], None]
UpdateHandler = Callable[[TContext], None]


# ===== FSM =====
class FSM(Generic[TState, TEvent, TContext]):
    def __init__(self, state_map: Dict[tuple[TState, TEvent], TransitionDef[TState, TContext]]):
        self._map = state_map
        self._on_enter: Dict[TState, TransitionHandler] = {}
        self._on_exit: Dict[TState, TransitionHandler] = {}
        self._update: Dict[TState, UpdateHandler] = {}

    def on(self, state: TState) -> 'FSM.StateBuilder':
        return self.StateBuilder(self, state)

    class StateBuilder:
        def __init__(self, fsm: 'FSM', state: TState):
            self._fsm = fsm
            self._state = state

        def on_enter(self, handler: TransitionHandler) -> 'FSM.StateBuilder':
            self._fsm._on_enter[self._state] = handler
            return self

        def on_exit(self, handler: TransitionHandler) -> 'FSM.StateBuilder':
            self._fsm._on_exit[self._state] = handler
            return self

        def update(self, handler: UpdateHandler) -> 'FSM.StateBuilder':
            self._fsm._update[self._state] = handler
            return self

        def on(self, state: TState) -> 'FSM.StateBuilder':
            return self._fsm.on(state)

    def trigger(self, current: TState, event: TEvent, context: TContext) -> TriggerResult[TState]:
        if (current, event) not in self._map:
            return TriggerResult(current, False, current)

        definition = self._map[(current, event)]

        if definition.guard and not definition.guard(context):
            return TriggerResult(current, False, current)

        next_state = definition.next_state

        if current in self._on_exit:
            self._on_exit[current](context, event, current, next_state)

        if next_state in self._on_enter:
            self._on_enter[next_state](context, event, current, next_state)

        return TriggerResult(next_state, True, current)

    def update(self, current: TState, context: TContext):
        if current in self._update:
            self._update[current](context)


# ===== Player Definitions =====
class PlayerState(Enum):
    Idle = auto()
    Running = auto()
    Paused = auto()
    Attacking = auto()

class PlayerEvent(Enum):
    Start = auto()
    Stop = auto()
    Pause = auto()
    Resume = auto()
    Attack = auto()

@dataclass
class PlayerContext:
    hp: float = 100.0
    position: Vector3 = field(default_factory=Vector3)
    weapon_equipped: bool = True

# ===== Player Owner Class =====
class Player:
    def __init__(self):
        self.current = PlayerState.Idle
        self.ctx = PlayerContext()

        state_map = {
            (PlayerState.Idle, PlayerEvent.Start): TransitionDef(PlayerState.Running, guard=lambda ctx: ctx.hp > 0),
            (PlayerState.Running, PlayerEvent.Attack): TransitionDef(PlayerState.Attacking, guard=lambda ctx: ctx.weapon_equipped),
            (PlayerState.Running, PlayerEvent.Stop): TransitionDef(PlayerState.Idle),
            (PlayerState.Attacking, PlayerEvent.Stop): TransitionDef(PlayerState.Idle),
        }

        self._fsm = FSM[PlayerState, PlayerEvent, PlayerContext](state_map)

        self._fsm.on(PlayerState.Idle)\
            .on_enter(lambda ctx, ev, f, t: self._log(f"[Player] {f.name} -> {t.name} via {ev.name}: Idle開始"))\
            .update(lambda ctx: self.ctx.hp + 0.1) \
            .on(PlayerState.Running)\
            .on_enter(lambda ctx, ev, f, t: self._log(f"[Player] {f.name} -> {t.name} via {ev.name}: 走り始め"))\
            .on_exit(lambda ctx, ev, f, t: self._log(f"[Player] {f.name} -> {t.name} via {ev.name}: 走り終わり"))\
            .update(lambda ctx: setattr(self.ctx, 'position', self.ctx.position + Vector3.Forward)) \
            .on(PlayerState.Attacking)\
            .on_enter(lambda ctx, ev, f, t: self._log(f"[Player] {f.name} -> {t.name} via {ev.name}: 攻撃開始"))\
            .on_exit(lambda ctx, ev, f, t: self._log(f"[Player] {f.name} -> {t.name} via {ev.name}: 攻撃終了"))\
            .update(lambda ctx: setattr(self.ctx, 'hp', self.ctx.hp - 0.5))

    def trigger(self, event: PlayerEvent):
        result = self._fsm.trigger(self.current, event, self.ctx)
        if result.changed:
            self.current = result.next_state
            print(f"[Player] 状態が遷移: {result.from_state.name} → {result.next_state.name}")
        else:
            print(f"[Player] 遷移なしまたはガードによりブロックされました: {self.current.name} (イベント: {event.name})")

    def update(self):
        self._fsm.update(self.current, self.ctx)

    def _log(self, msg: str):
        print(msg)
