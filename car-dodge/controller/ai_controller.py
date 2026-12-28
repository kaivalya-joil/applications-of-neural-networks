import socket
import time

HOST = "127.0.0.1"
PORT = 4242

client = socket.socket(socket.AF_INET, socket.SOCK_STREAM)

try:
    client.connect((HOST, PORT))
    print("Connected to ROAD RUSH!")

    print("Moving LEFT")
    client.sendall(b"0\n")
    time.sleep(2)

    print("Staying")
    client.sendall(b"1\n")
    time.sleep(2)

    print("Moving RIGHT")
    client.sendall(b"2\n")
    time.sleep(2)

    print("Staying")
    client.sendall(b"1\n")
    time.sleep(2)

except ConnectionRefusedError:
    print("Start ROAD RUSH first!")

finally:
    client.close()