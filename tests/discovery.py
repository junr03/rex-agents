"""Use real terminal reports to select between panes with the same label."""

import json
from contextlib import ExitStack
from shutil import copyfile

from client import Client, api, cli, flavor, local, wait_for, wait_for_agents, work


def run(stack):
    copyfile("examples/init.lua", work / "server.lua")
    cli(local, "config", "reload")
    wait_for_agents(local)
    origin = cli(local, "new", "--shell=none", "--", "cat")
    agents = cli(local, "block", "new", "-s", origin, flavor)
    cli(local, "block", "call", "-s", origin, "-b", agents, "resize", '{"columns":80,"rows":10}')

    def capture():
        return cli(local, "capture", "-s", origin, "-b", agents, "--trim")

    wait_for(capture, "No reporting agents")
    source = Client(stack, local)
    source.attach(origin)
    source.press(origin)
    assert source.receive("client.key")["handled"]

    def report(*records):
        sequence = "".join(r"\033]7501;" + record + r"\007" for record in records)
        return ["--shell=none", "--", "bash", "-c", f"printf '{sequence}'; exec cat"]

    owner = cli(local, "new", "界work", *report(
        "state=working:app=codex:title=QnVpbGQ=", "state=blocked:id=worker"))
    other = cli(local, "split", "-s", owner, *report("state=idle:app=codex"))
    cli(local, "split", "-s", origin, *report("state=working:app=cargo"))
    cli(local, "split", "-s", origin, *report("state=working"))
    cli(local, "focus", "-s", origin, agents)

    def method(name):
        return json.loads(cli(local, "block", "call", "-s", origin, "-b", agents, name))

    def refresh():
        source.press(origin, "r")
        source.receive("client.key")
        return len(method("list_agents")["rows"])

    wait_for(refresh, 2)
    rows = method("list_agents")["rows"]
    assert {row["label"] for row in rows} == {"shell"}
    assert {row["host"] for row in rows} == {"local"}
    parent = next(row for row in rows if row["block_id"] != other)
    assert len(parent["records"]) == 2
    assert parent["records"][1]["effective_app"] == "codex"
    line = "界work / " + parent["tab"] + " / shell"
    assert [row["state"] for row in rows] == ["blocked", "idle"]
    assert parent["children"] == 1 and parent["child_states"] == {"blocked": 1}
    wait_for(lambda: "○ Idle" in capture(), True)
    screen = [line.rstrip() for line in capture().splitlines()]
    assert screen[0] == "Agents · 2 panes"
    assert screen[3].split() == [*line.split(), "+1", "child"]
    assert screen[4].startswith("Codex @ local · ") and screen[4].endswith("now")
    assert screen[2:9] == [
        "◆ Awaiting input  1", screen[3], screen[4], "",
        "○ Idle  1", "· " + line, "  " + screen[4],
    ], screen
    vt = cli(local, "capture", "-s", origin, "-b", agents, "--format=vt", "--trim")
    assert "\x1b[38;5;3m◆ Awaiting input" in vt
    assert "\x1b[7m" + line in vt
    assert "\x1b[2m· \x1b[0m" + line in vt
    assert "\x1b[2m\x1b[7mCodex @ local" in vt
    assert "\x1b[2m  Codex @ local" in vt
    for width in (17, 18):
        cli(local, "block", "call", "-s", origin, "-b", agents, "resize",
            json.dumps(dict(columns=width, rows=3)))
        wait_for(lambda: "…" in capture() and "shell" in capture(), True)

    def key(name, text="", mods=""):
        source.send("client.key", session_id=origin, key=dict(
            key=name, action="press", text=text, mods=mods, consumed_mods="",
            unshifted_codepoint=ord(text) if text else 0, composing=False,
        ))
        source.receive("client.key")

    key("key_g", "G", "shift")
    assert method("get_selection")["row"]["block_id"] == other
    key("slash", "?", "shift")
    wait_for(lambda: "Close help" in capture(), True)
    source.press(origin)
    assert source.receive("client.key")["handled"]
    key("slash", "?", "shift")
    key("slash", "/")
    for letter in "jrkg":
        key("key_" + letter, letter)
    wait_for(lambda: "No matches" in capture() and "/jrkg" in capture(), True)
    key("escape", "\x1b")
    assert not method("get_selection").get("row")
    key("arrow_down")
    assert method("get_selection")["row"]["block_id"] == parent["block_id"]
    key("slash", "/")
    for letter in "build":
        key("key_" + letter, letter)
    wait_for(lambda: "/build" in capture(), True)
    assert method("get_selection")["row"]["block_id"] == parent["block_id"]
    key("escape", "\x1b")
    source.press(origin, "j")
    source.receive("client.key")
    target = method("get_selection")["row"]
    assert target["block_id"] == rows[1]["block_id"]
    cli(local, "focus", "-s", owner, rows[0]["block_id"])
    source.press(origin)
    source.accept_selection(owner, target["window_id"])
    assert source.receive("client.key")["handled"]
    source.attach(owner)
    source.check_focus(owner, target["window_id"], target["block_id"])
    cli(local, "block", "call", "-s", origin, "-b", agents, "resize", '{"columns":80,"rows":2}')
    source.press(origin)
    request = source.receive("client_perform_requested")
    source.send("client.reply", call_id=request["call_id"],
                error=dict(code="refused", message="Remote Control disabled"))
    assert source.receive("client.key")["handled"]
    wait_for(lambda: "Remote Control" in capture() and "Enter" not in capture(), True)
    assert capture().startswith(line)
    source.press(origin)
    assert source.receive("client.key")["handled"]  # Dismiss first, no implicit retry.
    source.send("client.key", session_id=origin, key=dict(
        key="escape", action="press", text="\x1b", mods="", consumed_mods="",
        unshifted_codepoint=27, composing=False,
    ))
    source.receive("client.key")
    wait_for(lambda: "Remote Control" in capture(), False)
    cli(local, "block", "close", "-s", owner, target["block_id"])
    source.press(origin)
    assert source.receive("client.key")["handled"]
    wait_for(lambda: "Pane closed" in capture(), True)
    assert not method("get_selection").get("row")
    assert len(method("list_agents")["rows"]) == 1
    source.press(origin)
    assert source.receive("client.key")["handled"]

    # Enter remembered this pane even if another instance appeared later.
    cli(local, "block", "new", "-s", owner, flavor)
    tab = api(local, "session.describe_block", session_id=origin, block_id=agents)["block"]["window_id"]
    source.send("client.action", session_id=owner, action="return_to_agents")
    source.accept_selection(origin, tab)
    source.receive("client.action")

    # Neither the first nor a later refresh may arm Enter for a replacement.
    source.attach(origin)
    wait_for(refresh, 1)
    assert refresh() == 1
    assert "Pane closed" in capture()
    assert not method("get_selection").get("row")
    source.press(origin)
    assert source.receive("client.key")["handled"]
    source.check_focus(origin, tab, agents)
    source.press(origin, "j")
    source.receive("client.key")
    assert method("get_selection")["row"]["block_id"] == parent["block_id"]
    wait_for(lambda: "Pane closed" in capture(), False)


with ExitStack() as clients:
    run(clients)
