"""Disconnect a registered socket while its owner keeps running."""

from contextlib import ExitStack
import json
import os
from select import select
import socket
import socketserver
import threading

from client import Client, api, cli, flavor, local, remote, wait_for, wait_for_agents, work


class Relay(socketserver.BaseRequestHandler):
    def handle(self):
        with socket.socket(socket.AF_UNIX) as owner:
            owner.connect(str(remote))
            while not self.server.offline.is_set():
                for src in select([self.request, owner], [], [], .05)[0]:
                    data = src.recv(65536)
                    if not data:
                        return
                    (owner if src is self.request else self.request).sendall(data)


class Endpoint(socketserver.ThreadingUnixStreamServer):
    def __enter__(self):
        self.offline = threading.Event()
        threading.Thread(target=self.serve_forever, args=(.05,), daemon=True).start()
        return self

    def __exit__(self, *args):
        self.offline.set()
        self.shutdown()
        self.server_close()
        endpoint.unlink()


endpoint = work / "relay.sock"
(work / "server.lua").write_text(f"""
rex.host({{label="owner",endpoint="unix://{endpoint}"}})
rex.plugin({{ name = "com.junr03.agents", module = "agents" }})
require("agents.remote")
""")
(work / "agents/routes.lua").chmod(0o600)
(work / "agents/routes.lua").write_text(f"""
local app = {{kind="peer",uid={os.getuid()},platform="macos",label="test Mac"}}
local pair = {{source=app,destination=app}}
return {{owner={{client_pairs={{pair}}}}}}
""")
cli(local, "config", "reload")
wait_for_agents(local)
origin = cli(local, "new", "--shell=none", "--", "cat")
agents = cli(local, "block", "new", "-s", origin, flavor)
cli(local, "block", "call", "-s", origin, "-b", agents, "resize", '{"columns":100,"rows":10}')


def screen():
    return cli(local, "capture", "-s", origin, "-b", agents, "--trim")


def method(name):
    return json.loads(cli(local, "block", "call", "-s", origin, "-b", agents, name))


def rows():
    return method("list_agents")["rows"]


wait_for(lambda: "Unreachable: owner" in screen(), True, attempts=120)
with Endpoint(str(endpoint), Relay):
    wait_for(screen, "No reporting agents")
    report = ["--shell=none", "--", "bash", "-c",
              r"printf '\033]7501;state=blocked:app=codex\007'; exec cat"]
    second = cli(remote, "new", "other", *report)
    wrong = cli(remote, "split", "-s", second, "--shell=none", "--", "cat")
    wait_for(lambda: len(rows()), 1)
    original = rows()[0]


def stale():
    return [r["block_id"] for r in rows() if r.get("unreachable")]


wait_for(stale, [original["block_id"]])
assert "Unreachable" not in screen()
with ExitStack() as stack:
    source, receiver = Client(stack, local), Client(stack, remote)
    source.attach(origin)
    receiver.attach(second)

    def press(key):
        source.press(origin, key)
        source.receive("client.key")

    launches = (work / "arguments").read_text().splitlines().count("-e")
    press("\r")
    wait_for(lambda: "Enter to retry" in screen(), True)
    assert (work / "arguments").read_text().splitlines().count("-e") == launches
    receiver.check_focus(second, original["window_id"], wrong)
    assert method("get_selection")["row"]["block_id"] == original["block_id"]
    with Endpoint(str(endpoint), Relay):
        wait_for(stale, [])
        wait_for(lambda: "Server offline" in screen(), False)
        source.press(origin)
        receiver.accept_selection(second, original["window_id"])
        source.receive("client.key")
        receiver.check_focus(second, original["window_id"], original["block_id"])

    wait_for(stale, [original["block_id"]])
    wait_for(lambda: "Unreachable: owner" in screen(), True, attempts=120)
    healthy = cli(local, "new", "healthy", *report)
    wait_for(lambda: len(rows()), 2)
    first = rows()[0]
    assert first["session_id"] == healthy
    press("g")
    source.press(origin)
    source.accept_selection(healthy, first["window_id"])
    source.receive("client.key")
    source.attach(healthy)
    source.check_focus(healthy, first["window_id"], first["block_id"])
    press("j")
    assert method("get_selection")["row"]["block_id"] == original["block_id"]

    cli(remote, "block", "close", "-s", second, original["block_id"])
    replacement = cli(remote, "split", "-s", second, *report)
    cli(remote, "focus", "-s", second, wrong)
    with Endpoint(str(endpoint), Relay):
        wait_for(lambda: sorted(r["block_id"] for r in rows()), sorted([first["block_id"], replacement]))
        assert not method("get_selection").get("row")
        press("\r")
        receiver.check_focus(second, original["window_id"], wrong)
        cli(remote, "window", "rename", "-s", second, "restored")
        wait_for(lambda: [r["tab"] for r in rows() if r.get("server")], ["restored"])

        def attached_workers():
            return len([c for c in api(remote, "client.list")["clients"]
                        if c.get("connection_state") == "connected" and second in c.get("session_ids", [])
                        and c.get("info", {}).get("kind") == "cli"])

        wait_for(attached_workers, 1)
