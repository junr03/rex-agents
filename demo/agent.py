"""Offline stand-in for a native agent, including resume by ID."""

import base64
import hashlib
import os
import sys
import time

name, verb, identity, *options = sys.argv[1:]
app, expected = {"codex": ("codex", "resume"), "claude": ("claude-code", "--resume")}[name]
assert verb == expected
state = options[0] if options else "idle"
print("\033[2J\033[3J\033[H", end="")
print(f"\033]7501;state={state}:app={app}\007", end="")
args = ",".join(base64.b64encode(arg.encode()).decode() for arg in (name, verb, identity))
body = f"pid={os.getpid()}:time={int(time.time())}:argv={args}"
mac = hashlib.sha256(f"{body}:{os.environ['OSC7577_TOKEN']}".encode()).hexdigest()
print(f"\033]7577;{body}:mac={mac}\007", end="")
print(f"Demo · {name} · {os.path.basename(os.getcwd())}")
print(f"{'Started' if options else 'Resumed'} conversation {identity}", flush=True)
for line in sys.stdin:
    if line.strip() == "/exit":
        break
print("\033]7501;state=clear\007", flush=True)
