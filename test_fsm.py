from fsm_logic import Player, PlayerEvent, PlayerState

def run_test_scenario():
    print("===== FSM Test Scenario Start =====\n")

    player = Player()

    def print_status():
        print(f"--- [Status] Current State: {player.current.name}, HP: {player.ctx.hp:.1f}, Position: {player.ctx.position} ---\n")

    print_status()

    # 1. Normal transition: Idle -> Running
    print(">>> 1. Triggering 'Start' event from Idle...")
    player.trigger(PlayerEvent.Start)
    print_status()

    # 2. Update state: Running should change position
    print(">>> 2. Calling Update() 3 times in Running state...")
    player.update()
    player.update()
    player.update()
    print_status()

    # 3. Guarded transition: Running -> Attacking (Success)
    print(">>> 3. Triggering 'Attack' with weapon equipped...")
    player.ctx.weapon_equipped = True
    player.trigger(PlayerEvent.Attack)
    print_status()

    # 4. Update state: Attacking should decrease HP
    print(">>> 4. Calling Update() twice in Attacking state...")
    player.update()
    player.update()
    print_status()

    # 5. Normal transition: Attacking -> Idle
    print(">>> 5. Triggering 'Stop' from Attacking...")
    player.trigger(PlayerEvent.Stop)
    print_status()

    # 6. Guarded transition (Blocked): Running -> Attacking
    print(">>> 6. Setting weapon_equipped to False and attempting to attack...")
    # First, go back to Running state
    player.trigger(PlayerEvent.Start)
    print("--- (Transitioned back to Running to set up test) ---")
    # Now, try the guarded transition
    player.ctx.weapon_equipped = False
    player.trigger(PlayerEvent.Attack)
    print_status()

    # 7. Undefined transition
    print(">>> 7. Triggering undefined 'Attack' event from Idle...")
    # Go back to Idle
    player.trigger(PlayerEvent.Stop)
    print("--- (Transitioned back to Idle to set up test) ---")
    # Try the undefined transition
    player.trigger(PlayerEvent.Attack)
    print_status()

    # 8. Guarded transition (Blocked by HP)
    print(">>> 8. Setting HP to 0 and attempting to start...")
    player.ctx.hp = 0
    player.trigger(PlayerEvent.Start)
    print_status()

    print("===== FSM Test Scenario End =====\n")


if __name__ == "__main__":
    run_test_scenario()
