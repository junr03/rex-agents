"""Exercise Park from a connected app. Reporters echo every unexpected key."""

import json
from contextlib import ExitStack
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


with ExitStack() as stack:
    call("resize", columns=26, rows=10)
    working = reporter("working")
    wait_for(lambda: len(call("list_agents")["rows"]), 1)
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
