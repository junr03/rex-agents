"""Exercise the public Agents methods over isolated CLI and app connections."""

import json
from contextlib import ExitStack
from shutil import copyfile

from client import Client, api, cli, flavor, local, remote, wait_for, wait_for_agents, work

copyfile("examples/init.lua", work / "server.lua")
cli(local, "config", "reload")
wait_for_agents(local)
origin = cli(local, "new", "--shell=none", "--", "cat")
agents = cli(local, "block", "new", "-s", origin, flavor)
report = ["--shell=none", "--", "bash", "-c",
          r"printf '\033]7501;state=working:app=codex\007'; exec cat"]
owner = cli(local, "new", *report)
other = cli(local, "split", "-s", owner, *report)


def call(name, **args):
    return json.loads(cli(local, "block", "call", "-s", origin, "-b", agents, name, json.dumps(args)))


def rows():
    return call("list_agents")["rows"]


wait_for(lambda: len(rows()), 2)
target, = [row for row in rows() if row["block_id"] != other]
assert all(row["state"] == "working" and row["tab"] == target["tab"] for row in rows())
identity = dict(session_id=owner, block_id=target["block_id"])
assert call("select", **identity)["row"] == target
assert call("get_selection")["row"] == target
for pane in (other, target["block_id"]):
    call("notice", target=dict(session_id=owner, block_id=pane), reason="closed", message="Pane closed.")
assert len(rows()) == 2 and call("get_selection")["can_jump"]
assert call("select")["reason"] == "invalid"
assert call("select", **dict(identity, server="wrong"))["reason"] == "stale"
assert call("select", **dict(identity, block_id=other[:10]))["reason"] == "stale"
assert call("refresh")["scheduled"]
assert call("get_selection")["row"] == target

with ExitStack() as stack:
    app = Client(stack, local)
    observer = Client(stack, local)
    app.attach(origin)
    observer.attach(owner)
    observer.check_focus(owner, target["window_id"], other)
    assert call("jump")["reason"] == "invalid"
    assert call("jump", session_id=owner, block_id=other)["reason"] == "stale"
    assert call("jump", **identity, client_id=app.id)["reason"] == "identity"
    observer.check_focus(owner, target["window_id"], other)
    app.send("block.method", session_id=origin, block_id=agents, method="jump", args=identity)
    app.accept_selection(owner, target["window_id"])
    assert app.receive("block.method")["ok"]
    observer.check_focus(owner, target["window_id"], target["block_id"])
    assert not cli(local, "capture", "-s", owner, "-b", target["block_id"], "--trim")
    # Only the successful caller should have a preference among multiple panes.
    cli(local, "block", "new", "-s", owner, flavor)
    tab = api(local, "session.describe_block", session_id=origin, block_id=agents)["block"]["window_id"]
    app.attach(owner)
    app.send("client.action", session_id=owner, action="return_to_agents")
    app.accept_selection(origin, tab)
    app.receive("client.action")
    observer.send("client.action", session_id=owner, action="agents_instances", args=dict(client_id=observer.id))
    assert not observer.receive("client.action")["result"].get("last")
    cli(local, "block", "close", "-s", owner, target["block_id"])
    wait_for(lambda: len(rows()), 1)
    assert not call("get_selection").get("row")
    assert call("jump", **identity)["reason"] == "stale"

spec = json.loads(cli(local, "block", "inspect", "-s", origin, agents, "--json"))
assert {"list_agents", "select", "get_selection", "refresh", "jump"} <= spec["api"]["methods"].keys()

with (work / "server.lua").open("a") as config:
    config.write(f'rex.host({{label="owner", endpoints={{"unix://{work}/missing.sock","unix://{remote}"}}}})\n')
cli(local, "config", "reload")
away = cli(remote, "new", *report)
wrong = cli(remote, "split", "-s", away, "--shell=none", "--", "cat")
call("refresh")
wait_for(lambda: any(r.get("server") == "owner" for r in rows()), True)
row, = [r for r in rows() if r.get("server") == "owner"]
destination = dict(server="owner", session_id=away, block_id=row["block_id"])
assert call("select", **destination)["ok"]
with ExitStack() as stack:
    app, receiver = Client(stack, local), Client(stack, remote)
    app.attach(origin)
    receiver.attach(away)
    duplicate = Client(stack, remote)
    app.send("block.method", session_id=origin, block_id=agents, method="jump", args=destination)
    assert app.receive("block.method")["reason"] == "identity"
    receiver.check_focus(away, row["window_id"], wrong)
    duplicate.ws.close()
    duplicate = Client(stack, local)
    app.send("block.method", session_id=origin, block_id=agents, method="jump", args=destination)
    assert app.receive("block.method")["reason"] == "identity"
    receiver.check_focus(away, row["window_id"], wrong)
    duplicate.ws.close()
    app.send("block.method", session_id=origin, block_id=agents, method="jump", args=destination)
    receiver.accept_selection(away, row["window_id"])
    assert app.receive("block.method")["ok"]
    receiver.check_focus(away, row["window_id"], row["block_id"])
    app.send("client.action", session_id=away, action="return_to_agents",
             server="owner", servers=[dict(name="owner", id="remote")])
    assert app.receive("client.action")["client_actions"] == [
        dict(action="session.select", args=dict(session_id=origin, window_id=tab))]
    app.check_focus(origin, tab, agents)
    receiver.ws.close()
    receiver = Client(stack, remote)
    receiver.attach(away)
    app.send("block.method", session_id=origin, block_id=agents, method="jump", args=destination)
    receiver.accept_selection(away, row["window_id"])
    assert app.receive("block.method")["ok"]
