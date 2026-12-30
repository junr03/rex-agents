"""Exercise Park from a connected app. Reporters echo every unexpected key."""

import json
import shlex
from contextlib import ExitStack
from pathlib import Path
from shutil import copyfile

from client import Client, api, cli, flavor, local, terminal, wait_for, wait_for_agents, work

copyfile("examples/init.lua", work / "server.lua")
cli(local, "config", "reload")
wait_for_agents(local)
origin = cli(local, "new", "--shell=none", "--", "cat")
agents = cli(local, "block", "new", "-s", origin, flavor)


def call(name, **args):
    return json.loads(cli(local, "block", "call", "-s", origin, "-b", agents, name, json.dumps(args)))


def screen():
    return cli(local, "capture", "-s", origin, "-b", agents, "--trim")


def reporter(state):
    report = rf"printf '\033]7501;state={state}:app=codex\007'; "
    reader = 'stty -echo; echo ready; while IFS= read -r -n1 k && [[ $k != X ]]; do echo "key=$k"; done'
    script = "(" + report + reader + r"); printf '\033]7501;state=clear\007'; " + terminal[-1]
    sid = cli(local, "new", *terminal[:-1], script)
    pane = api(local, "session.list_blocks", session_id=sid)["blocks"][0]["block_id"]
    return dict(session_id=sid, block_id=pane)


def verified_prompt(app):
    # Rex rejects resume programs installed beneath the working directory.
    project = work / "project"
    project.mkdir(exist_ok=True)
    sid = cli(local, "new", "--cwd", str(project), "--shell=none", "--", "bash", "--norc", "--noprofile")
    pane = api(local, "session.list_blocks", session_id=sid)["blocks"][0]["block_id"]
    identity = "01932ae3-1cb4-7ac7-a444-ce3092084186"
    binary = work / "bin" / ("codex" if app == "codex" else "claude")
    fixture = Path(__file__).resolve().with_name("conversations.py")

    def send(text):
        cli(local, "send", "-s", sid, "-b", pane, "--submit", text)

    def capture():
        return cli(local, "capture", "-s", sid, "-b", pane, "--trim")

    send("original=$$; PATH=" + shlex.quote(str(binary.parent)) + ":$PATH " + shlex.join([str(binary), str(fixture), "fixture", app, identity, ""]))
    wait_for(lambda: [r.get("conversation_id") for r in call("list_agents")["rows"]], [identity])
    call("select", session_id=sid, block_id=pane)
    for group in ("Idle", "Done"):
        if group == "Done":
            send("done")
        wait_for(lambda: call("get_selection")["row"]["group"], group)
        before = capture()
        result = call("park_selected")
        assert not result["ok"] and "Quit manually" in result["message"], result
        assert "Quit manually" in " ".join(screen().split()), screen()
        assert capture() == before
        assert call("get_selection")["row"]["conversation_id"] == identity
        call("dismiss")

    send("clear-exit" if app == "codex" else "exit")
    wait_for(lambda: call("list_agents")["rows"], [])
    send('[[ $$ == "$original" ]] && echo shell-"survived"')
    wait_for(lambda: "shell-survived" in capture(), True)
    call("toggle_parked")
    wait_for(lambda: [(row["group"], row["conversation_id"]) for row in call("list_agents")["rows"]
                      if row["application"] == app], [("Parked", identity)])
    call("toggle_parked")


call("resize", columns=70, rows=12)
for application in ("codex", "claude-code"):
    verified_prompt(application)


with ExitStack() as stack:
    call("resize", columns=26, rows=10)
    working = reporter("working")
    wait_for(lambda: len(call("list_agents")["rows"]), 1)
    call("select", **working)
    others = [reporter(state) for state in ("blocked", "done", "idle")]
    wait_for(lambda: len(call("list_agents")["rows"]), 4)
    app = Client(stack, local)
    app.attach(origin)
    app.press(origin, "p")
    app.receive("client.key")
    wait_for(lambda: "! Cannot park" in screen(), True)
    assert "Still working. Wait" in " ".join(screen().split()), screen()
    assert screen().splitlines()[-1].endswith("Enter Jump"), screen()
    assert cli(local, "capture", "-s", working["session_id"], "-b", working["block_id"], "--trim") == "ready"
    for dest, reason in zip(others, ("Awaiting input", "Done does not prove readiness", "No resume ID")):
        call("select", **dest)
        assert "! Cannot park" not in screen()
        before = screen()
        result = call("park_selected")
        assert not result["ok"] and reason in result["message"], result
        assert reason in " ".join(screen().split()), screen()
        assert call("get_selection")["row"]["block_id"] == dest["block_id"]
        call("dismiss")
        assert screen() == before
        assert cli(local, "capture", "-s", dest["session_id"], "-b", dest["block_id"], "--trim") == "ready"
    # The shell remains usable after the reporter leaves.
    call("select", **working)
    call("park_selected")
    cli(local, "send", "-s", working["session_id"], "-b", working["block_id"], "X")
    wait_for(lambda: not call("get_selection").get("row"), True)
    assert "! Cannot park" not in screen(), screen()
    assert not call("park_selected")["ok"]
    assert "Refresh the list" in " ".join(screen().split()), screen()
    assert "Jump" not in screen(), screen()
    assert "key=" not in cli(local, "capture", "-s", working["session_id"], "-b", working["block_id"])
