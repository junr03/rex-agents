"""Exercise Enter through a disposable app and native resume reporters."""

import json
import os
import shlex
import sys
from contextlib import ExitStack
from pathlib import Path
from shutil import copyfile

from client import Client, api, cli, flavor, local, wait_for, wait_for_agents, work

key = "01932ae3-1cb4-7ac7-a444-ce3092084186"
project = work / "work space"
project.mkdir()
copyfile("examples/init.lua", work / "server.lua")
cli(local, "config", "reload")
wait_for_agents(local)
origin = cli(local, "new", "--shell=none", "--", "cat")
agents = cli(local, "block", "new", "-s", origin, flavor)
owner = cli(local, "new", "--cwd", str(project), "--shell=none", "--", "bash", "--norc", "--noprofile")


def blocks(sid):
    return api(local, "session.list_blocks", session_id=sid)["blocks"]


def method(name):
    return json.loads(cli(local, "block", "call", "-s", origin, "-b", agents, name))


def screen():
    return cli(local, "capture", "-s", origin, "-b", agents)


def rows():
    return method("list_agents")["rows"]


def send(pane, text):
    cli(local, "send", "-s", owner, "-b", pane, "--submit", text)


def park(name, app, verb):
    binary = work / "bin" / name
    fixture = work / "fixture" / name
    fixture.parent.mkdir(exist_ok=True)
    copyfile(sys.executable, fixture)
    fixture.chmod(0o700)
    reporter = Path(__file__).resolve().with_name("conversations.py")
    command = shlex.join([str(fixture), str(reporter), "fixture", app, key, ""])
    binary.write_text(f"""#!{os.environ['SHELL']}
[ "$#" = 2 ] && [ "$1" = "{verb}" ] && [ "$2" = "{key}" ] || exit 2
[ . -ef {shlex.quote(str(project))} ] || exit 3
[ ! -e "$HOME/empty" ] || exit 1
PATH={shlex.quote(str(fixture.parent))}:$PATH exec {command}
""")
    binary.chmod(0o700)
    send(shell, "PATH=" + shlex.quote(str(fixture.parent)) + ":$PATH " + command)
    wait_for(lambda: any(r.get("conversation_id") == key and r["application"] == app and r["group"] == "Idle" for r in rows()), True)
    send(shell, "exit")
    wait_for(lambda: any(r["group"] == "Parked" and r["application"] == app for r in rows()), True)
    method("select_last")


shell = blocks(owner)[0]["block_id"]
method("toggle_parked")
cli(local, "block", "call", "-s", origin, "-b", agents, "resize", '{"columns":120,"rows":14}')
with ExitStack() as stack:
    client = Client(stack, local)
    client.attach(origin)
    park("codex", "codex", "resume")
    assert "Enter Resume" in screen()
    renamed = work / "renamed"
    project.rename(renamed)
    client.press(origin)
    client.receive("client.key")
    wait_for(lambda: "Enter Retry" in screen(), True)
    assert "local" in screen() and str(project) in screen()
    assert len(blocks(owner)) == 1
    renamed.rename(project)
    viewer = Client(stack, local, "other Mac")
    viewer.attach(owner)
    old_tab = api(local, "session.view", session_id=owner)["active_window_id"]
    client.press(origin)
    wait_for(lambda: len(blocks(owner)), 2, attempts=15)
    target = next(b for b in blocks(owner) if b["block_id"] != shell)
    try:
        client.accept_selection(owner, target["window_id"])
    except TimeoutError:
        print(screen())
        print(cli(local, "capture", "-s", owner, "-b", target["block_id"], "--trim"))
        for method_name in ("process", "program_status", "program_resume_records"):
            print(method_name, api(local, "com.superlogical.terminal." + method_name,
                                   session_id=owner, block_id=target["block_id"], args={}))
        raise
    client.receive("client.key")
    client.attach(owner)
    viewer.send("session.view", session_id=owner)
    view = viewer.receive("session.view")
    assert view["active_window_id"] == old_tab
    assert next(w for w in view["windows"] if w["window_id"] == target["window_id"])["focused_block_id"] == target["block_id"]
    wait_for(lambda: [(r["group"], r.get("conversation_id")) for r in rows()], [("Idle", key)])
    client.send("client.action", session_id=owner, action="return_to_agents")
    client.accept_selection(origin, blocks(origin)[0]["window_id"])
    client.receive("client.action")
    assert method("get_selection")["row"]["block_id"] == target["block_id"]
    client.press(origin)
    client.accept_selection(owner, target["window_id"])
    client.receive("client.key")
    assert len(blocks(owner)) == 2

    park("claude", "claude-code", "--resume")
    for char in "tfuture work\r":
        client.press(origin, char)
        client.receive("client.key")
    wait_for(lambda: method("get_selection")["row"].get("tags"), ["future work"])
    original = method("get_selection")["row"]
    (work / "empty").touch()
    client.press(origin)
    client.receive("client.key")
    wait_for(lambda: "Enter Retry" in screen(), True, attempts=35)
    assert "Claude Code exited" in screen()
    assert method("get_selection")["row"] == original
    (work / "empty").unlink()
    cli(local, "session", "kill", owner)
    client.press(origin)

    def resumed():
        return next((r for r in rows() if r["application"] == "claude-code" and r["group"] == "Idle"), None)

    wait_for(lambda: bool(resumed()), True, attempts=18)
    live = resumed()
    assert live["conversation_id"] == key and live["tags"] == ["future work"]
    assert live["session_id"] not in (owner, origin)
    client.accept_selection(live["session_id"], live["window_id"])
    client.receive("client.key")
    cli(local, "send", "-s", live["session_id"], "-b", live["block_id"], "--submit", "clear-exit")
    wait_for(lambda: any(r["application"] == "claude-code" and r["group"] == "Parked" for r in rows()),
             True, attempts=20)
