"""Use real terminal reports to select between panes with the same label."""

import json
from contextlib import ExitStack
from shutil import copyfile

from client import Client, api, cli, flavor, local, wait_for, wait_for_agents, work


def run(stack):
    copyfile("examples/init.lua", work / "server.lua")
    with (work / "server.lua").open("a") as config:
        config.write('rex.unbind("k", "com.junr03.select_previous")\n')
        config.write('rex.bind("n", "com.junr03.select_previous")\n')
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
    spec = json.loads(cli(local, "block", "inspect", "-s", origin, agents, "--json"))
    assert spec["block"]["creator_name"] == "com.junr03"
    defaults = {binding["key"]: binding["action"] for binding in spec["api"]["keys"]}
    assert defaults == {
        "j": "select_next", "down": "select_next", "k": "select_previous", "up": "select_previous",
        "g": "select_first", "G": "select_last", "/": "filter", "?": "toggle_help",
        "o": "toggle_parked",
        "esc": "dismiss", "enter": "jump_selected", "r": "refresh", "t": "edit_tag",
        "p": "park_selected", "T": "manage_tags", "tab": "toggle_tag_choice",
    }, defaults
    source.send("client.keymap", server_actions="configured")
    bindings = source.receive("client.keymap")["bindings"]
    assert any(b.get("block_type") == "com.junr03" and b["keys"] == ["n"] for b in bindings)
    assert not any(b["keys"] == ["enter"] and not b.get("block_type") for b in bindings)
    source.press(origin)
    source.receive("client.key")

    def report(*records):
        sequence = "".join(r"\033]7501;" + record + r"\007" for record in records)
        return ["--shell=none", "--", "bash", "-c", f"printf '{sequence}'; exec cat"]

    owner = cli(local, "new", "界work", *report(
        "state=working:app=codex:title=Rml4IHdpZGdldA==", "state=blocked:id=worker"))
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
    key("key_k", "k")
    assert method("get_selection")["row"]["block_id"] == other
    key("key_n", "n")
    assert method("get_selection")["row"]["block_id"] == parent["block_id"]
    key("slash", "?", "shift")
    wait_for(lambda: "j/k Scroll" in capture(), True)
    assert "No resume ID" in capture(), capture()
    cli(local, "block", "call", "-s", origin, "-b", agents, "resize", '{"columns":80,"rows":14}')
    wait_for(lambda: "Manage tags" in capture(), True)
    assert "Navigation" in capture() and "shell" in capture()
    vt = cli(local, "capture", "-s", origin, "-b", agents, "--format=vt", "--trim")
    assert "\x1b[38;5;4mNavigation" in vt and "\x1b[38;5;3mEnter" in vt
    assert "\x1b[2mJump or resume" in vt
    key("slash", "/")
    for letter in "tag":
        key("key_" + letter, letter)
    key("enter", "\r")
    wait_for(lambda: "Help /tag" in capture(), True)
    assert "Manage tags" in capture() and "Navigation" not in capture()
    key("escape", "\x1b")
    wait_for(lambda: "Navigation" in capture(), True)
    source.press(origin)
    source.receive("client.key")
    key("slash", "?", "shift")
    key("slash", "/")
    for letter in "jrkgn":
        key("key_" + letter, letter)
    wait_for(lambda: "jrkgn" in capture(), True)
    assert "No matches" not in capture()
    key("enter", "\r")
    wait_for(lambda: "No matches" in capture() and "/jrkgn" in capture(), True)
    key("escape", "\x1b")
    assert not method("get_selection").get("row")
    key("arrow_down")
    assert method("get_selection")["row"]["block_id"] == parent["block_id"]
    key("slash", "/")
    for letter in "widget":
        key("key_" + letter, letter)
    key("enter", "\r")
    wait_for(lambda: "/widget" in capture(), True)
    assert len(method("list_agents")["rows"]) == 1
    key("slash", "/")
    key("key_n", "n")
    wait_for(lambda: "Filter  n" in capture(), True)
    key("escape", "\x1b")
    wait_for(lambda: "/widget" in capture() and "Filter  n" not in capture(), True)
    key("key_p", "p")
    wait_for(lambda: "! Cannot park" in capture(), True)
    key("escape", "\x1b")
    wait_for(lambda: "/widget" in capture() and "! Cannot park" not in capture(), True)
    assert method("get_selection")["row"]["block_id"] == parent["block_id"]
    key("escape", "\x1b")
    source.press(origin, "j")
    source.receive("client.key")
    target = method("get_selection")["row"]
    assert target["block_id"] == rows[1]["block_id"]
    cli(local, "focus", "-s", owner, rows[0]["block_id"])
    source.press(origin)
    source.accept_selection(owner, target["window_id"])
    source.receive("client.key")
    source.attach(owner)
    source.check_focus(owner, target["window_id"], target["block_id"])
    cli(local, "block", "call", "-s", origin, "-b", agents, "resize", '{"columns":80,"rows":2}')
    source.press(origin)
    request = source.receive("client_perform_requested")
    source.send("client.reply", call_id=request["call_id"],
                error=dict(code="refused", message="Remote Control disabled"))
    source.receive("client.key")
    wait_for(lambda: "Remote Control" in capture() and "Enter" not in capture(), True)
    assert capture().startswith(line)
    source.press(origin)
    source.receive("client.key")  # Dismiss first, no implicit retry.
    source.send("client.key", session_id=origin, key=dict(
        key="escape", action="press", text="\x1b", mods="", consumed_mods="",
        unshifted_codepoint=27, composing=False,
    ))
    source.receive("client.key")
    wait_for(lambda: "Remote Control" in capture(), False)
    cli(local, "block", "close", "-s", owner, target["block_id"])
    source.press(origin)
    source.receive("client.key")
    wait_for(lambda: "Pane closed" in capture(), True)
    assert not method("get_selection").get("row")
    assert len(method("list_agents")["rows"]) == 1
    source.press(origin)
    source.receive("client.key")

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
    source.receive("client.key")
    source.check_focus(origin, tab, agents)
    source.press(origin, "j")
    source.receive("client.key")
    assert method("get_selection")["row"]["block_id"] == parent["block_id"]
    wait_for(lambda: "Pane closed" in capture(), False)


with ExitStack() as clients:
    run(clients)
