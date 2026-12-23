"""Run the one-row experiment with real Rex servers and disposable control clients."""

import json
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


def wait_for(read, expected):
    for _ in range(60):
        value = read()
        if value == expected:
            return
        time.sleep(0.05)
    raise AssertionError(f"Expected {expected!r}, got {value!r}")


class Client:
    """Use the public control socket and explicitly acknowledge session.select."""

    def __init__(self, stack, server):
        self.ws = stack.enter_context(unix_connect(
            str(server), uri="ws://localhost/api/control", subprotocols=["rex.control.v1"]
        ))
        self.ws.send(json.dumps(dict(type="hello", api_revision=65, api_min_revision=0)))
        self.id = json.loads(self.ws.recv(timeout=3))["client"]["id"]

    def send(self, method, **params):
        self.ws.send(json.dumps(dict(type="request", method=method, id=method, payload=params)))

    def receive(self, method, *, expect_error=False):
        while True:
            message = json.loads(self.ws.recv(timeout=6))
            if message["type"] == "event":
                event = message["payload"]
                if event["type"] == "client_perform_requested":
                    assert method == event["type"], "Unexpected client selection"
                    return event["payload"]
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

    def check_focus(self, session, tab, block):
        self.send("session.view", session_id=session)
        view = self.receive("session.view")
        assert view["active_window_id"] == tab
        assert next(w for w in view["windows"] if w["window_id"] == tab)["focused_block_id"] == block


def run_case(stack, name, server=local, execution_host=None):
    source = Client(stack, local)
    receiver = source if server == local else Client(stack, server)
    observer = Client(stack, server)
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
        stale = Client(stack, local)
        disconnected = Client(stack, server)
        disconnected.ws.close()
        route = f'''server = "unix://{server}",
            clients = {{ ["{source.id}"] = "{receiver.id}", ["{stale.id}"] = "{disconnected.id}" }},'''
    (work / "agents/target.lua").write_text(f'''
        return {{ label = "Narrow 界target", session_id = "{owner}", block_id = "{target}", {route} }}
    ''')
    shutil.copyfile("examples/init.lua", work / "server.lua")
    cli(local, "config", "reload")
    wait_for(lambda: any(
        f["flavor"] == flavor
        for c in json.loads(cli(local, "block", "types", "--json"))["creators"]
        for f in c["flavors"]
    ), True)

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

    before = inventory()
    tabs, panes = before[server, owner]
    assert tab in tabs and target in panes
    if server != local:
        for unmapped in (Client(stack, local), stale):
            unmapped.attach(origin)
            unmapped.press(origin)
            assert unmapped.receive("client.key", expect_error=True)

    def capture():
        return cli(server, "capture", "-s", owner, "-b", target, "--trim")

    wait_for(capture, "ready")
    view = api(server, "session.view", session_id=owner)
    assert next(w for w in view["windows"] if w["window_id"] == tab)["focused_block_id"] == wrong
    if name == "tab":
        assert view["active_window_id"] != tab
    launches = work / "launches"
    launches.write_text("")
    source.press(origin)
    if origin != owner or name == "tab":
        request = receiver.receive("client_perform_requested")
        assert request["action"] == "session.select"
        assert request["args"] == {"session_id": owner, "window_id": tab}
        receiver.send("client.reply", call_id=request["call_id"], result=None)
    assert source.receive("client.key")["handled"]
    count = len(launches.read_text().splitlines())
    assert count == int(server != local), f"{name} jump launched {count} CLI processes"
    if origin != owner:
        receiver.attach(owner)
    receiver.check_focus(owner, tab, target)
    observer.check_focus(owner, tab, target)
    assert inventory() == before
    receiver.press(owner, "x")
    assert not receiver.receive("client.key")["handled"]
    wait_for(capture, "ready\nkey=x")
    receiver.press(owner)
    assert not receiver.receive("client.key")["handled"]
    wait_for(capture, "ready\nkey=x\nkey=")
    print(f"{name} passed")


for case, destination, execution_host in [
    ("pane", local, None),
    ("tab", local, None),
    ("session", local, None),
    ("server", remote, None),
    ("execution host", remote, "execution"),
]:
    with ExitStack() as clients:
        run_case(clients, case, destination, execution_host)
