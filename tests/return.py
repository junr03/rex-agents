"""Exercise Return through actual client requests to isolated Rex servers."""

import json
import os
from contextlib import ExitStack
from pathlib import Path

from client import Client, api, cli, flavor, local, remote, terminal, wait_for_agents, work

(work / "server.lua").write_text(
    Path("examples/init.lua").read_text().replace(
        '.setup()', '.setup({ shortcut = "cmd+shift+a" })')
)
cli(local, "config", "reload")
wait_for_agents(local)


def instances(server, session):
    return [b for b in api(server, "session.list_blocks", session_id=session)["blocks"]
            if b["flavor"] == flavor and b.get("window_id")]


with ExitStack() as stack:
    source = Client(stack, local)
    origin = cli(local, "new", *terminal)
    source.attach(origin)
    shortcuts = api(local, "client.keymap", server_actions="configured")["bindings"]
    assert [b["action"] for b in shortcuts if b["keys"] == ["shift+cmd+a"]] == [
        "return_to_agents", "client.key.forward"]
    source.send("client.action", session_id=origin, action="return_to_agents")
    source.receive("client.action")
    [created] = instances(local, origin)
    source.check_focus(origin, created["window_id"], created["block_id"])
    # A Mac action can arrive on its bundled server while viewing a remote
    # session. Return must target the local Agents pane using that same app.
    away_view = cli(remote, "new", *terminal)
    cli(local, "split", "-s", origin, *terminal)
    source.send("client.action", session_id=away_view, action="return_to_agents",
                server="away", servers=[dict(name="away", id="remote")])
    result = source.receive("client.action")
    assert result["client_actions"] == [
        dict(action="session.select", args=dict(session_id=origin, window_id=created["window_id"]))]
    source.check_focus(origin, created["window_id"], created["block_id"])
    source.send("client.action", session_id=origin, action="return_to_agents")
    source.receive("client.action")
    assert instances(local, origin) == [created]
    other = cli(local, "new", *terminal)
    second = cli(local, "block", "new", "-s", other, flavor)
    source.attach(other)
    source.send("client.key", session_id=other, key=dict(
        key="key_a", action="press", text="", mods="shift+super", consumed_mods="",
        unshifted_codepoint=97, composing=False))
    source.accept_selection(origin, created["window_id"])
    assert source.receive("client.key")["handled"]
    observer = Client(stack, local, "other Mac")
    observer.attach(other)
    observer.send("client.action", session_id=other, action="return_to_agents")
    while True:
        request = json.loads(observer.ws.recv(timeout=2))["payload"]["payload"]
        if "prompt" in request:
            break
    assert {item["id"] for item in request["prompt"]["items"]} == {created["block_id"], second}
    observer.send("client.reply", call_id=request["call_id"], result={"ids": [second]})
    observer.receive("client.action")
    observer.send("client.action", session_id=other, action="return_to_agents")
    observer.receive("client.action")
    cli(local, "block", "close", "-s", origin, created["block_id"])
    source.send("client.action", session_id=origin, action="return_to_agents")
    source.accept_selection(other, instances(local, other)[0]["window_id"])
    source.receive("client.action")
    cli(local, "block", "new", "-s", origin, flavor)
    app = f'{{ kind="peer", uid={os.getuid()}, platform="macos", label="test Mac" }}'
    (work / "remote.lua").write_text(f"""
        rex.host({{label="home",endpoints={{"unix://{work}/missing.sock","unix://{local}"}}}})
        rex.plugin({{name="com.junr03.agents", module="agents"}})
        local app = {app}
        local pair = {{ source = app, destination = app }}
        local home = {{ client_pairs = {{ pair }} }}
        require("agents.return").setup({{ routes = {{ home = home }} }})
    """)
    cli(remote, "config", "reload")
    wait_for_agents(remote)
    away = Client(stack, remote)
    away_session = cli(remote, "new", *terminal)
    away.attach(away_session)
    away.send("client.action", session_id=away_session, action="return_to_agents")
    source.accept_selection(other, instances(local, other)[0]["window_id"])
    away.receive("client.action")
    assert not instances(remote, away_session)
    observer.check_focus(other, instances(local, other)[0]["window_id"], second)
    assert cli(remote, "capture", "-s", away_session, "--trim") == "ready"

    # A bystander must never replace the intended app after disconnect.
    source.ws.close()
    away.send("client.action", session_id=away_session, action="return_to_agents")
    away.receive("client.action", expect_error=True)
    observer.check_focus(other, instances(local, other)[0]["window_id"], second)
    assert not instances(remote, away_session)
    local_choice = cli(remote, "block", "new", "-s", away_session, flavor)
    away.send("client.action", session_id=away_session, action="return_to_agents")
    away.receive("client.action")
    away.check_focus(away_session, instances(remote, away_session)[0]["window_id"], local_choice)
    print("Return passed")
