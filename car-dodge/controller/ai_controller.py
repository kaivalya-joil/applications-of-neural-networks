
import socket
import json

HOST = "127.0.0.1"
PORT = 4242

LANES = [160.0, 300.0, 440.0]
PLAYER_MAX_SPEED = 400.0
MAX_VERTICAL_DISTANCE = 800.0
MAX_SCORE = 500


def get_lane(x):
    """Convert an X position into lane index: 0, 1, or 2."""
    return min(range(3), key=lambda i: abs(LANES[i] - x))


def get_game_state(game_data):
    """Convert raw Godot JSON into a fixed-size numerical state."""

    player = game_data["player"]
    player_x = player["x"]
    player_y = player["y"]

    # 1. Player lane: -1, 0, or 1
    player_lane = get_lane(player_x) - 1

    # 2. Normalized horizontal velocity
    velocity = max(
        -1.0,
        min(1.0, player["velocity_x"] / PLAYER_MAX_SPEED)
    )

    state = [player_lane, velocity]

    # Find obstacles that are ahead of the player
    obstacles_ahead = []

    for obstacle in game_data["obstacles"]:
        distance = player_y - obstacle["y"]

        if distance > 0:
            obstacles_ahead.append((distance, obstacle))

    # Closest obstacle first
    obstacles_ahead.sort(key=lambda item: item[0])

    # 3–8. Three nearest obstacles
    for i in range(3):
        if i < len(obstacles_ahead):
            distance, obstacle = obstacles_ahead[i]

            obstacle_lane = get_lane(obstacle["x"]) - 1
            normalized_distance = min(
                1.0,
                distance / MAX_VERTICAL_DISTANCE
            )

            state.append(obstacle_lane)
            state.append(normalized_distance)

        else:
            # No obstacle in this slot
            state.append(0.0)
            state.append(1.0)

    # 9. Normalized score
    normalized_score = min(
        1.0,
        max(0.0, game_data["score"] / MAX_SCORE)
    )

    state.append(normalized_score)

    return state


client = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
client.connect((HOST, PORT))

print("Connected to ROAD RUSH!")
print("Converting live game data into AI inputs...\n")

buffer = ""

try:
    while True:
        data = client.recv(4096)

        if not data:
            break

        buffer += data.decode("utf-8")

        while "\n" in buffer:
            message, buffer = buffer.split("\n", 1)

            if not message.strip():
                continue

            game_data = json.loads(message)

            state = get_game_state(game_data)

            print("Game status:", game_data["game_status"])
            print("Score:", game_data["score"])
            print("AI input:", state)
            print("Number of inputs:", len(state))
            print("-" * 50)

except KeyboardInterrupt:
    print("\nStopping receiver...")

finally:
    client.close()
