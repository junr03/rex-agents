"""Observe real Rex records through the installed Agents block."""

import base64
import hashlib
import json
import os
import shlex
import sys
import time
from pathlib import Path
from shutil import copyfile


def report(fields):
    body = f"pid={os.getpid()}:time={int(time.time())}:{fields}"
    mac = hashlib.sha256(f"{body}:{os.environ['OSC7577_TOKEN']}".encode()).hexdigest()
    print(f"\033]7577;{body}:mac={mac}\007", end="", flush=True)


def fixture(app, identity, suffix):
    print(f"\033]7501;state=idle:app={app}:title=U2FtZQ=={suffix}\007", flush=True)
    while identity != "exit":
        command = ["codex", "resume"] if app == "codex" else ["claude", "--resume"]
        command.append(identity)
        report("argv=" + ",".join(base64.b64encode(arg.encode()).decode() for arg in command))
        identity = input()
    print("\033]7501;state=clear\007", flush=True)


if sys.argv[1] == "fixture":
    fixture(*sys.argv[2:])
    sys.exit(0)

from client import api, cli, flavor, local, wait_for, wait_for_agents, work

one = "01932ae3-1cb4-7ac7-a444-ce3092084186"
two = "01932ae3-1cb4-7ac7-a444-ce3092084187"
copyfile("examples/init.lua", work / "server.lua")
cli(local, "config", "reload")
wait_for_agents(local)
(work / "project").mkdir(exist_ok=True)
sid = cli(local, "new", "--cwd", str(work / "project"), "--shell=none", "--", "bash", "--norc", "--noprofile")
pane = api(local, "session.list_blocks", session_id=sid)["blocks"][0]["block_id"]


def send(text):
    cli(local, "send", "-s", sid, "-b", pane, "--submit", text)


def start(app, identity, suffix=""):
    binary = work / "bin" / ("codex" if app == "codex" else "claude")
    send("PATH=" + shlex.quote(str(binary.parent)) + ":$PATH " + shlex.join([str(binary), str(Path(__file__).resolve()), "fixture", app, identity, suffix]))


def method(name):
    return json.loads(cli(local, "block", "call", "-s", sid, "-b", agents, name))


def reporting():
    result = cli(local, "block", "call", "-s", sid, "-b", pane, "program_resume_records")
    return bool(json.loads(result).get("records"))


def finish():
    send("exit")
    wait_for(reporting, False, attempts=180)


def saved():
    return sorted((row["application"], row["conversation_id"]) for row in method("list_conversations")["rows"])


if len(sys.argv) > 2:
    agents = cli(local, "block", "new", "-s", sid, flavor)
    assert saved() == [("claude-code", one), ("claude-code", two), ("codex", one), ("codex", two)]
    sys.exit(0)

start("codex", one)
wait_for(reporting, True)
finish()
agents = cli(local, "block", "new", "-s", sid, flavor)
wait_for(saved, [("codex", one)])
other = cli(local, "block", "new", "-s", sid, flavor)
start("codex", one)
wait_for(lambda: len(method("list_agents")["rows"]), 1)
wait_for(lambda: method("list_agents")["rows"][0].get("conversation_id"), one)
method("select_first")
assert "prompt ownership" in method("park_selected")["message"]
method("dismiss")
send(two)
wait_for(lambda: method("list_agents")["rows"][0].get("conversation_id"), two)
assert "Conversation changed" in method("park_selected")["message"]
assert not method("get_selection")["can_jump"]
method("dismiss")
wait_for(saved, [("codex", one), ("codex", two)])
send("fixture-sensitive-argument")
wait_for(lambda: method("list_agents")["rows"][0].get("conversation_error"), "Unverified resume ID")
for name in ("list_agents", "list_conversations"):
    assert "fixture-sensitive-argument" not in json.dumps(method(name))
assert "fixture-sensitive-argument" not in (work / ".rex-agents/conversations.json").read_text()
finish()
for block in (agents, other):
    cli(local, "block", "close", "-s", sid, block)
cli(local, "config", "reload")
wait_for_agents(local)
start("claude-code", one)
wait_for(reporting, True)
finish()
agents = cli(local, "block", "new", "-s", sid, flavor)
wait_for(saved, [("claude-code", one), ("codex", one), ("codex", two)])
start("claude-code", two)
wait_for(lambda: len(method("list_agents")["rows"]), 1)
wait_for(lambda: method("list_agents")["rows"][0].get("conversation_id"), two)
wait_for(lambda: len(saved()), 4)
finish()
start("codex", "01932ae3-1cb4-7ac7-a444-ce3092084188", ":id=worker")
wait_for(reporting, True)
wait_for(lambda: len(method("list_agents")["rows"]), 1)
method("refresh")
wait_for(lambda: method("list_agents")["rows"][0].get("conversation_error"), "Unsupported agent or worker")
assert "conversation_id" not in method("list_agents")["rows"][0]
finish()
assert len(saved()) == 4
