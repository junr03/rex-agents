"""Edit conversation tags through the installed block on disposable Rex servers."""

import json
import shlex
import sys
from contextlib import ExitStack
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from shutil import copyfile

from client import Client, api, cli, flavor, inventory, local, wait_for, wait_for_agents, work

one = "01932ae3-1cb4-7ac7-a444-ce3092084186"
two = "01932ae3-1cb4-7ac7-a444-ce3092084187"
copyfile("examples/init.lua", work / "server.lua")
cli(local, "config", "reload")
wait_for_agents(local)
project = work / "project"
project.mkdir(exist_ok=True)
sid = cli(local, "new", "--cwd", str(project), "--shell=none", "--", "bash", "--norc", "--noprofile")
pane = api(local, "session.list_blocks", session_id=sid)["blocks"][0]["block_id"]
block = cli(local, "block", "new", "-s", sid, flavor)


def send(text, session=sid, terminal=pane):
    cli(local, "send", "-s", session, "-b", terminal, "--submit", text)


def start(app, session=sid, terminal=pane):
    binary = work / "bin" / ("codex" if app == "codex" else "claude")
    reporter = Path(__file__).resolve().with_name("conversations.py")
    send("PATH=" + shlex.quote(str(binary.parent)) + ":$PATH " + shlex.join([str(binary), str(reporter), "fixture", app, one, ""]), session, terminal)
    wait_for(lambda: len(method("list_agents")["rows"]), 1)
    method("select_first")
    wait_for(lambda: selected().get("conversation_id"), one)


def method(name):
    return json.loads(cli(local, "block", "call", "-s", sid, "-b", block, name))


def selected():
    return method("get_selection").get("row") or {}


def edit(client, name, session=sid):
    for char in "t" + name + "\r":
        client.press(session, char)
        client.receive("client.key")


if len(sys.argv) > 2:
    start("codex")
    wait_for(lambda: selected().get("tags"), ["future work"])
    sys.exit(0)


with ExitStack() as stack:
    client = Client(stack, local)
    client.attach(sid)
    start("codex")
    client.press(sid, "t")
    client.receive("client.key")
    editing = cli(local, "capture", "-s", sid, "-b", block)
    assert "Codex @ local" in editing and "Add or remove tag" in editing.splitlines()[-1], editing
    for char in "future work\r":
        client.press(sid, char)
        client.receive("client.key")
    wait_for(lambda: selected().get("tags"), ["future work"])
    assert selected()["group"] == "Idle"
    assert "future work" in cli(local, "capture", "-s", sid, "-b", block)

    def keys(text):
        for char in text:
            if char == "\x1b":
                client.send("client.key", session_id=sid, key=dict(
                    key="escape", action="press", text=char, mods="", consumed_mods="",
                    unshifted_codepoint=27, composing=False,
                ))
            else:
                client.press(sid, char)
            client.receive("client.key")

    def matches():
        return [row["conversation_id"] for row in method("list_agents")["rows"]]

    def manage(key="key_t", text="T", mods="shift"):
        client.send("client.key", session_id=sid, key=dict(
            key=key, action="press", text=text, mods=mods, consumed_mods="",
            unshifted_codepoint=ord(text.lower()), composing=False,
        ))
        client.receive("client.key")

    def screen():
        return cli(local, "capture", "-s", sid, "-b", block)

    assert "t Tag" in screen()
    manage()
    assert "[x] future work" in screen() and "Codex @ local" in screen(), screen()
    manage("tab", "\t", "")
    assert "[ ] future work" in screen()
    keys("\x1b")
    assert selected()["tags"] == ["future work"]
    keys("tnew tag")
    editing = cli(local, "capture", "-s", sid, "-b", block)
    assert "[future work]" in editing and "Codex @ local" in editing, editing
    if "enter choose" in editing:
        assert 'Use "new tag"' in editing, editing
    else:
        assert "#1 future work" in editing.splitlines()[-2] and "new tag" in editing.splitlines()[-1], editing
    assert "Enter Jump" not in editing
    keys("\x1b")
    assert selected()["conversation_id"] == one and selected()["tags"] == ["future work"]

    keys("/Future Work\r")
    assert matches() == [one]
    assert selected()["conversation_id"] == one
    keys('/tag:"FUTURE work"\r')
    assert matches() == [one]
    keys("/junk\x1b")
    assert matches() == [one]
    assert '/tag:"FUTURE work"' in cli(local, "capture", "-s", sid, "-b", block)
    keys("\x1b")
    edit(client, "urgent")
    wait_for(lambda: selected().get("tags"), ["future work", "urgent"])
    send(two)
    wait_for(lambda: selected().get("conversation_id"), two)
    assert not selected().get("tags")
    edit(client, "urgent")
    wait_for(lambda: selected().get("tags"), ["urgent"])
    edit(client, "urgent")
    wait_for(lambda: selected().get("tags"), None)
    assert selected()["conversation_id"] == two
    edit(client, "future workload")
    wait_for(lambda: selected().get("tags"), ["future workload"])
    keys("/future work\r")
    assert two in matches()
    keys('/tag:"future work"\r')
    assert two not in matches()
    assert not selected()
    keys("\x1b")
    assert matches() == [two]
    assert not selected()
    keys("j")
    assert selected()["conversation_id"] == two
    for query in ("local", "Same", "project"):
        keys("/" + query + "\r")
        assert two in matches()
        assert selected()["conversation_id"] == two
    keys("\x1b")
    assert len(method("list_conversations")["rows"]) == 2
    send(one)
    wait_for(lambda: selected().get("tags"), ["future work", "urgent"])
    edit(client, "urgent")
    wait_for(lambda: selected().get("tags"), ["future work"])
    other = Client(stack, local)
    other_sid = cli(local, "new", "--shell=none", "--", "cat")
    other_block = cli(local, "block", "new", "-s", other_sid, flavor)
    other.attach(other_sid)

    def other_tags():
        result = cli(local, "block", "call", "-s", other_sid, "-b", other_block, "get_selection")
        return (json.loads(result).get("row") or {}).get("tags")

    wait_for(other_tags, ["future work"])
    # Another client edits after the checklist opens. Save must not clear its tag.
    manage()
    manage("tab", "\t", "")
    edit(other, "review", other_sid)
    wait_for(other_tags, ["future work", "review"])
    keys("\r")
    wait_for(lambda: "Tags changed" in screen(), True)
    assert other_tags() == ["future work", "review"]
    keys("\x1b")
    edit(other, "review", other_sid)
    wait_for(lambda: selected().get("tags"), ["future work"])

    with ThreadPoolExecutor(2) as pool:
        first = pool.submit(edit, client, "local")
        second = pool.submit(edit, other, "shared", other_sid)
        first.result()
        second.result()
    expected = ["future work", "local", "shared"]
    wait_for(lambda: sorted(other_tags()), expected)
    wait_for(lambda: sorted(selected()["tags"]), expected)
    edit(client, "local")
    edit(other, "shared", other_sid)
    wait_for(other_tags, ["future work"])
    store = work / ".rex-agents"
    store.chmod(0o500)
    try:
        edit(client, "discard")
        wait_for(lambda: "Could not save tag" in cli(local, "capture", "-s", sid, "-b", block), True)
        assert selected()["tags"] == ["future work"]
        assert method("get_selection")["can_jump"]
    finally:
        store.chmod(0o700)
    send("exit")
    wait_for(lambda: method("list_agents")["rows"], [])
    before = inventory()
    keys("o")
    wait_for(matches, [one, two])
    keys("j")
    assert selected()["group"] == "Parked"
    assert selected()["tags"] == ["future work"]
    cli(local, "block", "call", "-s", sid, "-b", block, "resize", '{"columns":80,"rows":6}')
    assert "t Tag" in screen()
    manage()
    keys("/workload\r")
    assert "[ ] future workload" in screen() and "[x] future work" not in screen(), screen()
    keys("\x1b")
    manage()
    assert "Parked" in screen() and "[x] future work" in screen(), screen()
    manage("tab", "\t", "")
    keys("j")
    manage("tab", "\t", "")
    keys("\r")
    wait_for(lambda: selected().get("tags"), ["future workload"])
    manage()
    manage("tab", "\t", "")
    keys("\r")
    wait_for(lambda: selected().get("tags"), None)
    edit(client, "future work")
    wait_for(lambda: selected().get("tags"), ["future work"])
    assert inventory() == before
    keys("t#1")
    editing = cli(local, "capture", "-s", sid, "-b", block)
    assert "Parked" in editing and "[future work]" in editing and "Enter Resume" not in editing, editing
    keys("\x1b")
    edit(client, "future work")
    wait_for(lambda: selected().get("tags"), None)
    assert selected()["conversation_id"] == one
    assert selected()["group"] == "Parked"
    edit(client, "future work")
    wait_for(lambda: selected().get("tags"), ["future work"])
    assert inventory() == before
    keys("o")
    for query in ("FUTURE", 'tag:"future work"'):
        assert matches() == []
        keys("/" + query + "\r")
        assert matches() == ([one, two] if query == "FUTURE" else [one])
        assert "[future work]" in cli(local, "capture", "-s", sid, "-b", block)
        keys("\x1b")

    # The same native resume record in a different Rex session owns the tags.
    resumed = cli(local, "new", "--cwd", str(project), "--shell=none", "--", "bash", "--norc", "--noprofile")
    terminal = api(local, "session.list_blocks", session_id=resumed)["blocks"][0]["block_id"]
    start("codex", resumed, terminal)
    wait_for(lambda: selected().get("tags"), ["future work"])
    assert selected()["group"] == "Idle" and selected()["block_id"] == terminal
    keys("o")
    assert matches() == [one, two]
    send("exit", resumed, terminal)
    wait_for(lambda: [row["group"] for row in method("list_agents")["rows"]], ["Parked", "Parked"])
    assert method("list_agents")["rows"][0]["tags"] == ["future work"]
    keys("o")
    start("claude-code")
    assert not selected().get("tags")
    send("exit")
    wait_for(lambda: method("list_agents")["rows"], [])
