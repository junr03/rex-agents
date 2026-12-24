"""Time Enter through session.select on isolated servers using the same app."""
import json
from contextlib import ExitStack
from pathlib import Path
from statistics import median
from time import perf_counter

from client import Client, api, cli, flavor, local, remote, wait_for, wait_for_agents, work

(work / "server.lua").write_text(Path("examples/init.lua").read_text()
                                 + f'rex.host({{label="owner",endpoint="unix://{remote}"}})\n')
cli(local, "config", "reload")
wait_for_agents(local)
origin = cli(local, "new", "--shell=none", "--", "cat")
report = ["--shell=none", "--", "bash", "-c",
          r"printf '\033]7501;state=working:app=codex\007'; exec cat"]
sessions = [cli(server, "new", *report) for server in (local, remote, remote)]
wrong = {s: cli(server, "split", "-s", s, "--shell=none", "--", "cat")
         for server, s in zip((local, remote, remote), sessions)}
agents = cli(local, "block", "new", "-s", origin, flavor)


def method(name, **args):
    return json.loads(cli(local, "block", "call", "-s", origin, "-b", agents, name, json.dumps(args)))


def launches():
    return (work / "arguments").read_text().splitlines().count("-e")


wait_for(lambda: len(method("list_agents")["rows"]), len(sessions))
targets = {row["session_id"]: row for row in method("list_agents")["rows"]}
with ExitStack() as stack:
    app, peer = Client(stack, local), Client(stack, remote)
    app.attach(origin)
    wait_for(launches, 1)
    target = targets[sessions[1]]
    # Even a real app cannot bypass the block by naming itself in an action.
    app.send("client.action", session_id=origin, action="agents_remote_jump", args=dict(
        client_id=app.id, server="owner", server_id=target["server_id"],
        session_id=sessions[1], block_id=target["block_id"]))
    assert app.receive("client.action")["result"]["reason"] == "identity"
    assert api(remote, "session.view", session_id=sessions[1])["windows"][0]["focused_block_id"] == wrong[sessions[1]]
    times = {"local": [], "remote": []}
    for i in range(10):
        for label, receiver, session in (("remote", peer, sessions[1 + i % 2]), ("local", app, sessions[0])):
            row = targets[session]
            server = remote if receiver is peer else local
            cli(server, "focus", "-s", session, wrong[session])
            identity = {k: row[k] for k in ("session_id", "block_id", "server", "server_id") if k in row}
            assert method("select", **identity)["ok"]
            start = perf_counter()
            app.press(origin)
            receiver.accept_selection(session, row["window_id"])
            elapsed = (perf_counter() - start) * 1000
            app.receive("client.key")
            assert api(server, "session.view", session_id=session)["windows"][0]["focused_block_id"] == row["block_id"]
            times[label].append(elapsed)
    for label, values in times.items():
        print(f"{label} first {values[0]:.1f} ms, median {median(values):.1f} ms, max {max(values):.1f} ms")
    assert launches() == 1, "Enter launched a new process"
    print("One preconnected worker served all remote jumps")

    def workers():
        peer.send("client.list", kinds=["cli"])
        return len([c for c in peer.receive("client.list").get("clients", [])
                    if c["connection_state"] == "connected"])

    # The scan and navigation connection both belong to the last Agents pane.
    wait_for(workers, 2)
    cli(local, "block", "close", "-s", origin, agents)
    wait_for(workers, 0)
