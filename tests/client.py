"""Run the one-row experiment with real Rex servers and disposable control clients."""

import json
import os
import shutil
import subprocess
import sys
import time
from contextlib import ExitStack
from pathlib import Path

from websockets.sync.client import unix_connect

work = Path(sys.argv[1])
local = work / "server.sock"
remote = work / "remote.sock"
flavor = "com.junr03.agents"
# A disposable terminal reports every input character, including an unexpected Enter.
terminal = [
    "--shell=none", "--", "bash", "-c",
    'stty -echo; echo ready; while IFS= read -r -n1 k; do echo "key=$k"; done',
]


def cli(server, *args):
    return subprocess.check_output(
        ["rex", "--autostart=false", "-S", f"unix://{server}", *args], text=True
    ).strip()


def api(server, method, **params):
    return json.loads(cli(server, "api", "call", method, json.dumps(params)))


def inventory():
    """Compare actual IDs so a replacement cannot pass as the original pane."""
    result = {}
    for server in (local, remote):
        for item in api(server, "session.list")["sessions"]:
            sid = item["session_id"]
            # An execution host can have a backing session without tabs.
            windows = api(server, "session.view", session_id=sid).get("windows", [])
            blocks = api(server, "session.list_blocks", session_id=sid)["blocks"]
            result[server, sid] = (
                {w["window_id"] for w in windows},
                {b["block_id"] for b in blocks},
            )
    return result


def wait_for(read, expected, attempts=60):
    for _ in range(attempts):
        value = read()
        if value == expected:
            return
        time.sleep(0.05)
    raise AssertionError(f"Expected {expected!r}, got {value!r}")


def wait_for_agents(server):
    # Config reload returns before the Lua block is available.
    wait_for(lambda: any(line.startswith(flavor) and "available" in line.split()
                         for line in cli(server, "block", "types").splitlines()), True)


class Client:
    """Use the public control socket and explicitly acknowledge session.select."""

    def __init__(self, stack, server, label="test Mac"):
        self.key_reply = None
        self.ws = stack.enter_context(unix_connect(
            str(server), uri="ws://localhost/api/control", subprotocols=["rex.control.v1"],
            # Bystanders keep events queued until the next assertion. Leave
            # room for Rex events so ping replies still reach the reader.
            max_queue=256,
        ))
        self.ws.send(json.dumps(dict(
            type="hello", api_revision=69, api_min_revision=0,
            client=dict(kind="app", label=label, name="Rex", platform="macos"),
        )))
        self.id = json.loads(self.ws.recv(timeout=3))["client"]["id"]

    def send(self, method, /, **params):
        self.ws.send(json.dumps(dict(type="request", method=method, id=method, payload=params)))

    def receive(self, method, *, expect_error=False):
        while True:
            # Native block keys may be acknowledged before session.select.
            if method == "client.key" and self.key_reply:
                message, self.key_reply = self.key_reply, None
            else:
                message = json.loads(self.ws.recv(timeout=6))
            if message["type"] == "event":
                event = message["payload"]
                if event["type"] == "client_perform_requested":
                    assert method == event["type"], "Unexpected client selection"
                    return event["payload"]
            elif method == "client_perform_requested" and message["id"] == "client.key":
                assert self.key_reply is None
                self.key_reply = message
            elif message["id"] == method:
                if expect_error:
                    return message["error"]["message"]
                assert "error" not in message, message.get("error")
                return message.get("payload")

    def attach(self, session):
        self.send("session.attach", session_id=session)
        self.receive("session.attach")

    def press(self, session, char="\r"):
        self.send("client.key", session_id=session, key=dict(
            key="enter" if char == "\r" else "key_" + char, action="press", text=char,
            mods="", consumed_mods="", unshifted_codepoint=ord(char), composing=False,
        ))

    def accept_selection(self, session, tab):
        request = self.receive("client_perform_requested")
        assert request["action"] == "session.select"
        assert request["args"] == {"session_id": session, "window_id": tab}
        self.send("client.reply", call_id=request["call_id"], result=None)

    def check_focus(self, session, tab, block):
        self.send("session.view", session_id=session)
        view = self.receive("session.view")
        assert view["active_window_id"] == tab
        assert next(w for w in view["windows"] if w["window_id"] == tab)["focused_block_id"] == block


def run_case(stack, name, server=local, execution_host=None):
    source = Client(stack, local)
    receiver = source if server == local else Client(stack, server)
    observer = Client(stack, server, "other Mac")
    host = ["--host", execution_host] if execution_host else []
    dest = json.loads(cli(server, "new", "--json", *host, *terminal))
    owner = dest["session_id"]
    tab = dest["initial_windows"][0]["window_id"]
    target = dest["initial_windows"][0]["block_ids"][0]
    origin = owner
    if name not in ("pane", "tab"):
        origin = cli(local, "new", "--shell=none", "--", "cat")
    if execution_host:
        block = api(server, "session.describe_block", session_id=owner, block_id=target)["block"]
        registered = api(server, "hosts.list")["hosts"]
        assert block["host"] == next(h["id"] for h in registered if h["label"] == execution_host)

    route = ""
    if server != local:
        stale = Client(stack, local, "stale Mac")
        disconnected = Client(stack, server, "stale Mac")
        disconnected.ws.close()
        route = f'''server = "unix://{server}",
            clients = {{ ["{source.id}"] = "{receiver.id}", ["{stale.id}"] = "{disconnected.id}" }},'''
    if name == "server":
        route += "connection_lifetime_seconds = 4,"
    if name == "paired":
        app = f'{{ kind = "peer", uid = {os.getuid()}, platform = "macos", label = "test Mac" }}'
        route = f'''server = "unix://{server}",
            client_pairs = {{ {{ source = {app}, destination = {app} }} }},'''
        source.ws.close()
        receiver.ws.close()
        source = Client(stack, local)
        receiver = Client(stack, server)
    (work / "agents/target.lua").write_text(f'''
        return {{ label = "Narrow 界target", session_id = "{owner}", block_id = "{target}", {route} }}
    ''')
    shutil.copyfile("examples/prototype-init.lua", work / "server.lua")
    cli(local, "config", "reload")
    wait_for_agents(local)

    if name != "pane":
        wrong = cli(server, "split", "-s", owner, "--shell=none", "--", "cat")
    if name == "tab":
        cli(local, "window", "new", "-s", origin, "--shell=none", "--", "cat")
    agents = cli(local, "block", "new", "-s", origin, flavor)
    source.attach(origin)
    observer.attach(owner)
    if name == "pane":
        wrong = agents
        for width, expected in [(16, "Narrow 界target"), (8, "Narrow")]:
            cli(local, "block", "call", "-s", origin, "-b", agents, "resize",
                json.dumps(dict(columns=width, rows=2)))
            wait_for(lambda: cli(local, "capture", "-s", origin, "-b", agents, "--trim"), expected)

    if name == "minimized":
        layer = api(server, "session.float_block", session_id=owner, block_id=target,
                    bounds=[0.1, 0.1, 0.6, 0.6])["layer_id"]
        api(server, "session.set_layer_state", session_id=owner, layer_id=layer, state="minimized")
    if name == "refused":
        source.press(origin)
        request = receiver.receive("client_perform_requested")
        receiver.send("client.reply", call_id=request["call_id"],
                      error=dict(code="refused", message="Remote Control disabled"))
        error = source.receive("client.key", expect_error=True)
        assert "Remote Control" in error and "refused" in error, error
        print(f"{name} passed")
        return
    if name == "race":
        source.press(origin)
        request = receiver.receive("client_perform_requested")
        cli(server, "block", "close", "-s", owner, target)
        receiver.send("client.reply", call_id=request["call_id"], result=None)
        error = source.receive("client.key", expect_error=True)
        assert "Pane closed" in error, error
        observer.check_focus(owner, tab, wrong)
        print(f"{name} passed")
        return
    if name == "closed":
        cli(server, "block", "close", "-s", owner, target)
        before = inventory()
        source.press(origin)
        error = source.receive("client.key", expect_error=True)
        assert "Pane closed" in error, error
        assert inventory() == before
        observer.check_focus(owner, tab, wrong)
        print(f"{name} passed")
        return
    if name == "detached":
        api(server, "session.detach_block", session_id=owner, block_id=target)
        before = inventory()
        source.press(origin)
        error = source.receive("client.key", expect_error=True)
        assert "Detached" in error and "place" in error, error
        assert inventory() == before
        observer.check_focus(owner, tab, wrong)
        print(f"{name} passed")
        return

    before = inventory()
    tabs, panes = before[server, owner]
    assert tab in tabs and target in panes
    launches = work / "launches"
    launches.write_text("")
    if name == "paired":
        duplicate = Client(stack, local)
        source.press(origin)
        error = source.receive("client.key", expect_error=True)
        assert "unique source" in error, error
        duplicate.ws.close()
        duplicate = Client(stack, server)
        source.press(origin)
        error = source.receive("client.key", expect_error=True)
        assert "unique destination" in error, error
        duplicate.ws.close()
    elif server != local:
        for caller, reason in (
            (Client(stack, local, "unknown Mac"), "No destination connection configured"),
            (stale, "Check the destination client ID in agents/target.lua"),
        ):
            caller.attach(origin)
            caller.press(origin)
            error = caller.receive("client.key", expect_error=True)
            assert reason in error, error

    def capture():
        return cli(server, "capture", "-s", owner, "-b", target, "--trim")

    wait_for(capture, "ready")
    view = api(server, "session.view", session_id=owner)
    assert next(w for w in view["windows"] if w["window_id"] == tab)["focused_block_id"] == wrong
    if name == "tab":
        assert view["active_window_id"] != tab
    source.press(origin)
    if origin != owner or name == "tab":
        receiver.accept_selection(owner, tab)
    assert source.receive("client.key")["handled"]
    count = len(launches.read_text().splitlines())
    assert count == int(server != local), f"{name} jump launched {count} CLI processes"
    if origin != owner:
        receiver.attach(owner)
    receiver.check_focus(owner, tab, target)
    observer.check_focus(owner, tab, target)
    if name == "minimized":
        view = api(server, "session.view", session_id=owner)
        restored = next(item for win in view["windows"] for item in win["layers"]
                        if item["layer_id"] == layer)
        assert restored.get("state", "normal") == "normal"
    assert inventory() == before
    receiver.press(owner, "x")
    assert not receiver.receive("client.key")["handled"]
    wait_for(capture, "ready\nkey=x")
    receiver.press(owner)
    assert not receiver.receive("client.key")["handled"]
    wait_for(capture, "ready\nkey=x\nkey=")
    if name == "server":
        def repeat_jump(expected_launches=1):
            cli(server, "focus", "-s", owner, wrong)
            source.press(origin)
            receiver.accept_selection(owner, tab)
            assert source.receive("client.key")["handled"]
            observer.check_focus(owner, tab, target)
            assert len(launches.read_text().splitlines()) == expected_launches

        def rejected(caller):
            cli(server, "focus", "-s", owner, wrong)
            caller.press(origin)
            caller.receive("client.key", expect_error=True)
            observer.check_focus(owner, tab, wrong)

        repeat_jump()
        receiver.ws.close()
        rejected(source)  # Never substitute the sole bystander.
        receiver = Client(stack, server)
        duplicate = Client(stack, server)
        rejected(source)
        duplicate.ws.close()
        repeat_jump()
        source.ws.close()
        source = Client(stack, local)
        source.attach(origin)
        duplicate = Client(stack, local)
        duplicate.attach(origin)
        rejected(duplicate)
        duplicate.ws.close()
        repeat_jump()
        receiver.ws.close()
        source.ws.close()
        source = Client(stack, local)
        source.attach(origin)
        receiver = Client(stack, server)
        repeat_jump()

        def attached_workers():
            return [c["client_id"] for c in api(server, "client.list")["clients"]
                    if c.get("connection_state") == "connected" and owner in c.get("session_ids", [])
                    and c.get("info", {}).get("kind") == "cli"]

        # Expiry must release the session, even after a config reload.
        assert len(attached_workers()) == 1
        wait_for(attached_workers, [], attempts=160)
        repeat_jump(2)
        cli(local, "config", "reload")
        wait_for(attached_workers, [], attempts=160)
    print(f"{name} passed")


if __name__ == "__main__":
    for case, destination, execution_host in [
        ("refused", local, None),
        ("refused", remote, None),
        ("race", local, None),
        ("race", remote, None),
        ("closed", local, None),
        ("minimized", local, None),
        ("detached", local, None),
        ("pane", local, None),
        ("tab", local, None),
        ("session", local, None),
        ("server", remote, None),
        ("paired", remote, None),
        ("execution host", remote, "execution"),
    ]:
        with ExitStack() as clients:
            run_case(clients, case, destination, execution_host)
