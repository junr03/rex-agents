"""Load just the distributed files on a clean server and check both placements."""

import json
import os
from contextlib import ExitStack
from pathlib import Path
from shutil import copyfile

from client import Client, api, cli, flavor, local, wait_for, wait_for_agents, work


def open_agents():
    wait_for_agents(local)
    return cli(local, "block", "new", "-s", session, flavor)


dist = Path(os.environ.get("REX_AGENTS_DIST", "."))
config = work / "server.lua"
copyfile(dist / "examples/init.lua", config)
cli(local, "config", "reload")
session = cli(local, "new", "--shell=none", "--", "bash", "-c",
              r"printf '\033]7501;state=working:app=codex\007'; exec cat")
target = cli(local, "block", "ls", "-s", session, "--short=false", "-q")
block = open_agents()


def selected():
    data = cli(local, "block", "call", "-s", session, "-b", block, "get_selection")
    return json.loads(data).get("row", {}).get("block_id")


with ExitStack() as stack:
    app = Client(stack, local)
    app.attach(session)
    tab = api(local, "session.view", session_id=session)["active_window_id"]
    wait_for(selected, target)
    for floating in (False, True):
        if floating:
            api(local, "session.float_block", session_id=session, block_id=block,
                bounds=[0.1, 0.1, 0.6, 0.6])
        app.check_focus(session, tab, block)
        cli(local, "block", "call", "-s", session, "-b", block, "resize", '{"columns":45,"rows":5}')
        wait_for(lambda: " / shell" in cli(local, "capture", "-s", session, "-b", block), True)
        if not floating:
            app.send("client.key", session_id=session, key=dict(
                key="slash", action="press", text="/", mods="", consumed_mods="",
                unshifted_codepoint=47, composing=False))
            app.receive("client.key")
            for char in "codex\r":
                app.press(session, char)
                app.receive("client.key")
            wait_for(lambda: "/codex" in cli(local, "capture", "-s", session, "-b", block), True)
            app.check_focus(session, tab, block)
        app.press(session)
        app.receive("client.key")
        wait_for(lambda: api(local, "session.view", session_id=session)["windows"][0]["focused_block_id"], target)
        app.check_focus(session, tab, target)
        app.send("client.action", session_id=session, action="return_to_agents")
        app.receive("client.action")
        app.check_focus(session, tab, block)

# Simulate an upgrade with private settings and an unrelated host registration.
cli(local, "block", "close", "-s", session, block)
host = f'rex.host({{label="other",endpoint="unix://{work}/remote.sock"}})\n'
config.write_text(host + config.read_text())
module = work / "agents"
settings = {"settings.lua": 'return { agents = { include = { codex = "Custom" } } }',
            "routes.lua": "-- private routes\nreturn {}"}
for name, content in settings.items():
    (module / name).chmod(0o600)
    (module / name).write_text(content)
backup = module.rename(work / "agents.previous")
module.mkdir()
for file in (dist / "agents").glob("*.lua"):
    copyfile(file, module / file.name)
for name in settings:
    copyfile(backup / name, module / name)
cli(local, "config", "reload")
block = open_agents()
wait_for(selected, target)
assert "Custom" in cli(local, "block", "call", "-s", session, "-b", block, "list_agents")

cli(local, "block", "close", "-s", session, block)
config.write_text(host)
cli(local, "config", "reload")
module.rename(work / "agents.disabled")
wait_for(lambda: flavor in cli(local, "block", "types"), False)
assert "other" in {host["label"] for host in api(local, "hosts.list")["hosts"]}
for name, content in settings.items():
    assert (work / "agents.disabled" / name).read_text() == content
