"""A disposable Rex control client. Only acknowledge requests for the test destination."""
import json
import subprocess
import sys
from pathlib import Path

from websockets.sync.client import unix_connect

work = Path(sys.argv[1])
socket = work / "server.sock"


def rex(*args):
    return json.loads(subprocess.check_output(
        ["rex", "--autostart=false", "-S", f"unix://{socket}", *args],
    ))


def send(ws, method, **params):
    ws.send(json.dumps(dict(type="request", method=method, id=method, payload=params)))


def receive(ws, method, *, expect_error=False):
    while True:
        message = json.loads(ws.recv(timeout=6))
        if message["type"] == "event":
            event = message["payload"]
            if event["type"] == "client_perform_requested":
                return event["payload"]
        elif message["id"] == method:
            if expect_error:
                return message["error"]["message"]
            assert "error" not in message, message.get("error")
            return message.get("payload")


def connect(path):
    ws = unix_connect(str(path), uri="ws://localhost/api/control", subprotocols=["rex.control.v1"])
    ws.send(json.dumps(dict(type="hello", api_revision=65, api_min_revision=0)))
    return ws, json.loads(ws.recv(timeout=3))["client"]["id"]


session = rex("api", "call", "-s", "Other", "session.view")["session_id"]
dest = rex("api", "call", "-s", "Source", "session.view")
tab = dest["windows"][0]["window_id"]
ws, client_id = connect(socket)
send(ws, "session.attach", session_id=session)
receive(ws, "session.attach")
key = dict(key="enter", action="press", text="\r", mods="", consumed_mods="",
           unshifted_codepoint=13, composing=False)
send(ws, "client.key", session_id=session, key=key)
request = receive(ws, "client.key")
assert request.get("action") == "session.select", request
assert request["args"] == {"session_id": dest["session_id"], "window_id": tab}
send(ws, "client.reply", call_id=request["call_id"], result=None)
assert receive(ws, "client.key")["handled"]
assert rex("api", "call", "-s", "Source", "session.view")["windows"][0]["focused_block_id"] == sys.argv[2]
ws.close()

# Each app has a separate connection to each Rex server.
remote = work / "remote.sock"
source, invoking = connect(socket)
receiver, destination = connect(remote)
observer, _ = connect(remote)
send(source, "session.attach", session_id=session)
receive(source, "session.attach")


def remote_rex(*args):
    return json.loads(subprocess.check_output(
        ["rex", "--autostart=false", "-S", f"unix://{remote}", *args],
    ))


def cross_server_case(*extra):
    stale, stale_source_id = connect(socket)
    disconnected, stale_target_id = connect(remote)
    disconnected.close()
    created = remote_rex("new", "--json", *extra, "--shell=none", "--", "cat")
    owner = created["session_id"]
    window = created["initial_windows"][0]["window_id"]
    remote_target = created["initial_windows"][0]["block_ids"][0]
    wrong = remote_rex("split", "-s", owner, "--json", "--shell=none", "--", "cat")["block_ids"][0]
    (work / "agents/target.lua").write_text(f"""
return {{
  label = "Remote",
  session_id = "{owner}", block_id = "{remote_target}",
  server = "unix://{remote}",
  clients = {{ ["{invoking}"] = "{destination}", ["{stale_source_id}"] = "{stale_target_id}" }},
}}
""")
    rex("config", "reload", "--json")

    other, _ = connect(socket)
    send(other, "session.attach", session_id=session)
    receive(other, "session.attach")
    send(other, "client.key", session_id=session, key=key)
    assert "No destination connection" in receive(other, "client.key", expect_error=True)
    other.close()
    send(stale, "session.attach", session_id=session)
    receive(stale, "session.attach")
    send(stale, "client.key", session_id=session, key=key)
    assert receive(stale, "client.key", expect_error=True)
    stale.close()
    before = remote_rex("api", "call", "-s", owner, "session.view")
    assert before["windows"][0]["focused_block_id"] == wrong
    send(source, "client.key", session_id=session, key=key)
    request = receive(receiver, "client_perform_requested")
    assert request["action"] == "session.select"
    assert request["args"] == {"session_id": owner, "window_id": window}
    send(receiver, "client.reply", call_id=request["call_id"], result=None)
    assert receive(source, "client.key")["handled"]
    view = remote_rex("api", "call", "-s", owner, "session.view")
    assert view["windows"][0]["focused_block_id"] == remote_target
    blocks = remote_rex("api", "call", "-s", owner, "session.list_blocks")["blocks"]
    assert {b["block_id"] for b in blocks} == {remote_target, wrong}
    if extra:
        assert next(b for b in blocks if b["block_id"] == remote_target)["host"]
    assert len(view["windows"]) == 1
    send(observer, "session.list")
    assert "sessions" in receive(observer, "session.list"), "Bystander received a client action"


cross_server_case()
cross_server_case("--host", "execution")
for client in (source, receiver, observer):
    client.close()
