"""A running Agents block follows reports, layout changes and Undo without refresh."""

import json
from contextlib import ExitStack
from shutil import copyfile

from client import Client, cli, flavor, local, wait_for, wait_for_agents, work


def run(stack):
    copyfile("examples/init.lua", work / "server.lua")
    cli(local, "config", "reload")
    wait_for_agents(local)
    origin = cli(local, "new", "--shell=none", "--", "cat")
    agents = cli(local, "block", "new", "-s", origin, flavor)
    cli(local, "block", "call", "-s", origin, "-b", agents, "resize", '{"columns":80,"rows":4}')

    def method(name):
        return json.loads(cli(local, "block", "call", "-s", origin, "-b", agents, name))

    def rows():
        return method("list_agents")["rows"]

    wait_for(lambda: cli(local, "capture", "-s", origin, "-b", agents, "--trim"), "No reporting agents")
    owner = cli(local, "new", "work", "--shell=none", "--", "cat")
    project = work / "project"
    project.mkdir()
    pane = cli(local, "split", "-s", owner, "--shell=none", "--", "bash", "-c",
               r'cd "$HOME/project"; '
               r"while read -r line; do printf '\033]7501;%s\007' $line; done")

    def report(record, expected):
        cli(local, "send", "-s", owner, "-b", pane, record)
        cli(local, "send-key", "-s", owner, "-b", pane, "enter")
        wait_for(lambda: [row["state"] for row in rows()], expected)

    report("state=working:app=codex", ["working"])
    assert rows()[0].get("cwd") == str(project.resolve()), rows()
    wait_for(lambda: "Codex @ local · project · now" in cli(local, "capture", "-s", origin, "-b", agents), True)
    report("state=blocked:id=child", ["blocked"])
    report("state=clear:id=child", ["working"])
    report("state=done:app=codex", ["done"])
    cli(local, "window", "rename", "-s", owner, "changed")
    wait_for(lambda: rows()[0]["tab"], "changed")
    cli(local, "block", "rename", "-s", owner, pane, "review")
    wait_for(lambda: "work / changed / review" in cli(local, "capture", "-s", origin, "-b", agents), True)
    source = Client(stack, local)
    source.attach(owner)
    source.send("block.close", session_id=owner, block_id=pane, undoable_for_secs=20)
    source.receive("block.close")
    wait_for(rows, [])
    source.send("client.undo_close")
    source.receive("client.undo_close")
    wait_for(lambda: [row["block_id"] for row in rows() if row.get("window_id")], [pane])
    source.send("session.destroy", session_id=owner, undoable_for_secs=20)
    source.receive("session.destroy")
    wait_for(rows, [])
    source.send("client.undo_close")
    source.receive("client.undo_close")
    wait_for(lambda: [row["block_id"] for row in rows()], [pane])
    assert not method("get_selection").get("row")


with ExitStack() as clients:
    run(clients)
