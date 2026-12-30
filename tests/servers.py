"""Discover a server by registration only, including a shell executing elsewhere."""
from contextlib import ExitStack
import json
import socket
import time
from client import Client, cli, flavor, local, remote, wait_for, wait_for_agents, work

# Simulate a GUI configured to launch the Rex 1.0.1 CLI for discovery.
scanner = work / "agents/scan.lua"
scanner.chmod(0o600)
scanner.write_text("rex.json.array = nil\n" + scanner.read_text())

slow = socket.socket(socket.AF_UNIX)
slow.bind(str(work / "slow.sock"))
slow.listen()
report = ["--shell=none", "--", "bash", "-c",
          r"printf '\033]7501;state=working:app=codex\007'; exec cat"]
(work / "server.lua").write_text(f"""
rex.host({{label="aslow",endpoint="unix://{work}/slow.sock"}})
rex.host({{label="owner",endpoint="unix://{remote}"}})
rex.host({{label="self",endpoint="unix://{local}"}})
rex.plugin({{ name = "com.junr03.agents", module = "agents" }})
require("agents.remote")
""")
cli(local, "config", "reload")
wait_for_agents(local)
first = cli(local, "new", "same", *report)
second = cli(remote, "new", "same", *report)
away = cli(remote, "split", "-s", second, "--host", "execution", *report)
cli(local, "window", "rename", "-s", first, "same")
cli(remote, "window", "rename", "-s", second, "same")
start = time.monotonic()
agents = cli(local, "block", "new", "-s", first, flavor)


def rows():
    return json.loads(cli(local, "block", "call", "-s", first, "-b", agents, "list_agents"))["rows"]


wait_for(lambda: {row["session_id"] for row in rows() if row.get("window_id")}, {first, second})
assert time.monotonic() - start < 3, "A slow server delayed discovery"
slow.close()
placed = [row for row in rows() if row.get("window_id")]
assert len(placed) == 3, placed
assert {(row["session"], row["tab"]) for row in placed} == {("same", "same")}
assert {(row.get("server"), row["host"]) for row in placed} == {
    (None, "local"), ("owner", "owner"), ("owner", "execution")}
assert next(row for row in placed if row["block_id"] == away)["server"] == "owner"
assert not any("client_pairs" in row or "endpoint" in row for row in rows())

with ExitStack() as clients:
    source, receiver = Client(clients, local), Client(clients, remote)
    source.attach(first)
    receiver.attach(second)
    for target in (row for row in placed if row.get("server")):
        wrong = next(row for row in placed if row.get("server") and row != target)
        cli(remote, "focus", "-s", second, wrong["block_id"])
        source.press(first, "g")
        source.receive("client.key")
        for _ in range(rows().index(target)):
            source.press(first, "j")
            source.receive("client.key")
        if target["host"] == "owner":
            cli(local, "block", "call", "-s", first, "-b", agents, "resize", '{"columns":62,"rows":5}')
            source.press(first)
            request = receiver.receive("client_perform_requested")
            receiver.send("client.reply", call_id=request["call_id"],
                          error=dict(code="refused", message="Remote Control disabled"))
            source.receive("client.key")
            screen = cli(local, "capture", "-s", first, "-b", agents, "--trim")
            assert "Mac refused. Check Remote Control in General. Esc to dismiss." in screen, screen
            cli(local, "block", "call", "-s", first, "-b", agents, "dismiss")
        source.press(first)
        receiver.accept_selection(second, target["window_id"])
        source.receive("client.key")
        receiver.check_focus(second, target["window_id"], target["block_id"])

cli(remote, "window", "rename", "-s", second, "new-name")
wait_for(lambda: {row["tab"] for row in rows() if row["session_id"] == second}, {"new-name"})
