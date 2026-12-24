"""Agents must never query an excluded registration."""

import json
from contextlib import ExitStack

from client import Client, cli, flavor, local, remote, wait_for, wait_for_agents, work

(work / "agents/settings.lua").chmod(0o600)  # The Nix store copy is read-only.
(work / "agents/settings.lua").write_text("""
return {
    layout = {
        first = { "agent", { field = "host", separator = " @ " }, right = { "children" } },
        second = false, dots = false,
    },
    agents = { include = { private = "Custom", codex = "Codex" }, exclude = { "codex" } },
    hosts = { include = { "local", "owner", "skip" }, exclude = { "skip" } },
}
""")
# Rex itself probes registered sockets on reload. Observe only the block's CLI.
with ExitStack() as stack:
    (work / "server.lua").write_text(f"""
rex.host({{label="skip",endpoint="unix://{work}/excluded.sock"}})
rex.host({{label="owner",endpoint="unix://{remote}"}})
rex.plugin({{ name = "com.junr03.agents", module = "agents" }})
require("agents.bindings")
require("agents.return").setup({{routes={{skip={{client_pairs={{}}}}}}}})
""")
    cli(local, "config", "reload")
    wait_for_agents(local)
    sessions = []
    for server in (local, remote):
        sessions.append(cli(server, "new", "--shell=none", "--", "bash", "-c",
                            r"printf '\033]7501;state=working:app=private\007\033]7501;state=blocked:id=child\007'; exec cat"))
        cli(server, "split", "-s", sessions[-1], "--shell=none", "--", "bash", "-c",
            r"printf '\033]7501;state=idle:app=codex\007'; exec cat")
    agents = cli(local, "block", "new", "-s", sessions[0], flavor)

    def rows():
        result = cli(local, "block", "call", "-s", sessions[0], "-b", agents, "list_agents")
        return sorted((r["host"], r["agent"], r["state"]) for r in json.loads(result)["rows"])

    wait_for(rows, [("local", "Custom", "blocked"), ("owner", "Custom", "blocked")])
    cli(local, "block", "call", "-s", sessions[0], "-b", agents, "resize", '{"columns":52,"rows":3}')

    def screen():
        return cli(local, "capture", "-s", sessions[0], "-b", agents, "--trim").splitlines()

    wait_for(lambda: len(screen()), 3)
    lines = screen()
    assert lines[0] == "◆ Awaiting input  2", lines
    assert sorted(" ".join(line.split()) for line in lines[1:]) == [
        "Custom @ local +1 child", "Custom @ owner +1 child",
    ], lines
    source = Client(stack, local)
    source.attach(sessions[0])
    source.send("client.action", session_id=sessions[0], action="agents_snapshot",
                args=dict(label="skip", start=True))
    assert not source.receive("client.action")["result"]
    source.send("client.action", session_id=sessions[0], action="return_to_agents")
    source.receive("client.action")
    arguments = (work / "arguments").read_text()
    assert "excluded.sock" not in arguments and str(remote) in arguments
