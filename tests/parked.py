"""Exercise Rex's resume protocol with a disposable interactive program."""

import base64
import hashlib
import json
import os
import shlex
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path


def report(fields):
    body = f"pid={os.getpid()}:time={int(time.time())}:{fields}"
    mac = hashlib.sha256(f"{body}:{os.environ['OSC7577_TOKEN']}".encode()).hexdigest()
    print(f"\033]7577;{body}:mac={mac}\007", end="", flush=True)


def fixture():
    command = [sys.executable, __file__, "fixture", sys.argv[2]]
    report("argv=" + ",".join(base64.b64encode(arg.encode()).decode() for arg in command))
    print("\033]7501;state=idle:app=codex\007", flush=True)
    action = input()
    if action == "quit":
        report("clear=1")
    print("\033]7501;state=clear\007", flush=True)


if sys.argv[1] == "fixture":
    fixture()
    sys.exit(0)

from client import api, cli, flavor, local, remote, wait_for, wait_for_agents, work


def action(server, name, **args):
    return json.loads(cli(server, "do", name, "--json", "--args", json.dumps(args)))


for name, server in (("server", local), ("remote", remote)):
    (work / f"{name}-probe.json").write_text("{}")
    config = work / f"{name}.lua"
    # The two test servers share HOME, so give their stores different names.
    config.write_text(Path("tests/parked.lua").read_text().replace("parked-probe", name + "-probe"))
    cli(server, "config", "reload")

# Observe future sessions without opening an Agents block.
events = work / "resume-events"
with events.open("w") as output:
    watcher = subprocess.Popen(
        ["rex", "--autostart=false", "-S", f"unix://{local}", "do",
         "--all", "--fail-fast", "--for", "60s", "tests/parked-watch.lua"],
        stdout=output,
    )


def observed(event):
    wait_for(lambda: event in events.read_text().splitlines(), True)


observed("ready")
sid = cli(local, "new", "--shell=none", "--", "bash", "--norc", "--noprofile")


def blocks():
    return api(local, "session.list_blocks", session_id=sid)["blocks"]


pane = blocks()[0]["block_id"]


def records(block, method="program_resume_records"):
    return json.loads(cli(local, "block", "call", "-s", sid, "-b", block,
                          method)).get("records") or []


def send(text):
    cli(local, "send", "-s", sid, "-b", pane, "--submit", text)


script = str(Path(__file__).resolve())
command = [sys.executable, script, "fixture", "one"]

send(shlex.join(command))
wait_for(lambda: len(records(pane)), 1)
assert records(pane)[0]["command"] == command
assert records(pane, "program_status")[0]["state"] == "idle"
identity = records(pane)[0]["command"][-1]
action(local, "probe_remember", id=identity, tag="future work")
observed("report one")
send("quit")
wait_for(lambda: records(pane), [])
observed("clear")
send(shlex.join([*command[:-1], "two"]))
wait_for(lambda: [r["command"][-1] for r in records(pane)], ["two"])
print("Explicit clear removed the first record. Same shell started a second conversation.")
action(local, "probe_remember", id=records(pane)[0]["command"][-1], tag="")
observed("report two")
send("exit-without-clear")
wait_for(lambda: records(pane), [], attempts=200)
observed("owner_exited")
assert watcher.wait(timeout=5) == 0
assert blocks()[0]["block_id"] == pane
print("Owner exit without clear removed the second record.")
cli(local, "config", "reload")
saved = action(local, "probe_list")["rows"]
assert set(saved) == {"fixture/one", "fixture/two"} and not saved["fixture/two"]
identity = next(key.split("/")[1] for key, tags in saved.items() if "future work" in tags)
cli(local, "window", "new", "-s", sid, "--shell=none", "--", *command[:-1], identity)
other = next(b["block_id"] for b in blocks() if b["block_id"] != pane)
wait_for(lambda: [r["command"][-1] for r in records(other)], ["one"])
print("Original conversation ID reported in a new tab after config reload.")
action(remote, "probe_remember", id="other", tag="Future Work")
action(remote, "probe_remember", id="other", tag="research")
with ThreadPoolExecutor(max_workers=4) as pool:
    list(pool.map(lambda i: action(local, "probe_remember", id="one", tag=str(i)), range(8)))
tags = action(local, "probe_list")["rows"]["fixture/one"]
assert set(tags) == {"future work", *map(str, range(8))}
remote_tags = action(remote, "probe_list")["rows"]["fixture/other"]
assert set(remote_tags) == {"future work", "research"}
assert set(tags) | set(remote_tags) == set(tags) | {"research"}
print("Concurrent tag calls persisted and two servers shared suggestions by name.")

# Compare the standalone watcher with the existing plugin's own event loop.
# Load the listener only in the test copy of Agents on the second server.

entry = work / "agents/init.lua"
entry.chmod(0o600)  # Nix copies the fixture from a read-only store.
with entry.open("a") as module:
    module.write("\n" + Path("tests/plugin-listener.lua").read_text())
with (work / "remote.lua").open("a") as config:
    config.write('\nrex.plugin({ name = "com.junr03.agents", module = "agents" })\n')
seen = work / "remote-probe.json.seen"
seen.touch()
cli(remote, "config", "reload")
wait_for_agents(remote)


def expect_report(count):
    session = cli(remote, "new", "--shell=none", "--", *command)
    wait_for(lambda: seen.read_text().splitlines(), ["one"] * count)
    cli(remote, "send", "-s", session, "--submit", "quit")


expect_report(1)
origin = cli(remote, "new", "--shell=none", "--", "cat")
block = cli(remote, "block", "new", "-s", origin, flavor)
expect_report(2)
cli(remote, "block", "close", "-s", origin, block)
wait_for(lambda: any(b["block_id"] == block for b in
                     api(remote, "session.list_blocks", session_id=origin)["blocks"]), False)
expect_report(3)
cli(remote, "config", "reload")
wait_for_agents(remote)
expect_report(4)
print("The plugin observed each fixture once before, during and after block use and after reload.")
