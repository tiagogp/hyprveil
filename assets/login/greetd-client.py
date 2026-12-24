#!/usr/bin/python3 -I
"""Carry greetd's messages between the login screen and its socket.

One JSON request per line in, one JSON response per line out. Quickshell 0.2.1
has a client of its own, but it treats a response that arrives in two pieces as
two broken ones, which makes a correct password fail now and then.
"""
import json
import os
import socket
import struct
import sys


def receive(link, size):
    data = b""
    while len(data) < size:
        part = link.recv(size - len(data))
        if not part:
            raise ConnectionError("greetd closed the connection")
        data += part
    return data


def main():
    with socket.socket(socket.AF_UNIX) as link:
        link.connect(os.environ["GREETD_SOCK"])
        for line in sys.stdin.buffer:
            body = json.dumps(json.loads(line), ensure_ascii=False).encode()
            link.sendall(struct.pack("=I", len(body)) + body)
            size = struct.unpack("=I", receive(link, 4))[0]
            print(json.dumps(json.loads(receive(link, size))), flush=True)


if __name__ == "__main__":
    try:
        main()
    except (OSError, KeyError, ValueError) as error:
        # Never the request itself: it can hold a password.
        print(f"greetd client: {type(error).__name__}", file=sys.stderr)
        sys.exit(1)
