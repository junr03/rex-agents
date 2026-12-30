"""Tag and resume a placed agent via its owner and a separate execution host."""
import json
import os
import shutil
import subprocess
import shlex
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from pathlib import Path

from client import Client, api, cli, flavor, local, remote, wait_for, wait_for_agents, work

one = "01932ae3-1cb4-7ac7-a444-ce3092084186"
execution = work / "execution.sock"
home = work / "execution"
home.mkdir()
init = Path("examples/init.lua").read_text()
(home / "init.lua").write_text(init)
shutil.copytree(work / "agents", home / "agents")
binary = work / "bin" / "codex"
project = work / "project"
project.mkdir()


def panel(server):
    sid = cli(server, "new", "--shell=none", "--", "cat")
    block = cli(server, "block", "new", "-s", sid, flavor)

    def call(method):
        return json.loads(cli(server, "block", "call", "-s", sid, "-b", block, method))

    return sid, call, block


def edit(client, sid, tag):
    for char in "t" + tag + "\r":
        client.press(sid, char)
        client.receive("client.key")


def reuse_suggestion():
    # Reuse a name from the execution host on a different local conversation.
    shell = cli(local, "new", "--cwd", str(project), "--shell=none", "--", "bash", "--norc", "--noprofile")
    cli(local, "send", "-s", shell, "--submit", "PATH=" + str(binary.parent) + ":$PATH " + shlex.join(command))

    def select_local():
        rows = call("list_agents")["rows"]
        for i, row in enumerate(rows):
            if not row.get("server") and row.get("conversation_id") == one:
                for char in "g" + "j" * i:
                    client.press(sid, char)
                    client.receive("client.key")
                return call("get_selection")["row"].get("host") == "local"

    wait_for(select_local, True)
    # Exercise numbered suggestions even on servers with native pickers.
    cli(local, "block", "call", "-s", sid, "-b", panel_id, "resize", '{"columns":80,"rows":5}')
    edit(client, sid, "Future Work")
    wait_for(lambda: call("get_selection")["row"].get("tags"), ["Future Work"])

    def suggestions():
        client.press(sid, "t")
        client.receive("client.key")
        return cli(local, "capture", "-s", sid, "-b", panel_id)

    def submit(text):
        for char in text + "\r":
            client.press(sid, char)
            client.receive("client.key")

    direct.unlink()
    call("refresh")
    wait_for(lambda: call("list_agents")["unreachable"].get("execution"), True)
    # The skipped alias still reaches the execution host. Neither it nor the
    # stale snapshot of the disconnected route should contribute names.
    screen = suggestions()
    assert "#1 Future Work" in screen and "#2 second" not in screen, screen
    submit("offline")
    wait_for(lambda: call("get_selection")["row"].get("tags"), ["Future Work", "offline"])
    edit(client, sid, "offline")
    wait_for(lambda: call("get_selection")["row"].get("tags"), ["Future Work"])
    direct.symlink_to(execution)
    wait_for(lambda: bool(call("list_agents")["unreachable"]), False)
    screen = suggestions()
    choices = next(line for line in screen.splitlines() if "#1 Future Work" in line)
    assert "#2 second" in choices and choices.lower().count("future work") == 1, screen
    submit("#2")
    wait_for(lambda: call("get_selection")["row"].get("tags"), ["Future Work", "second"])
    assert sorted(stored("list_conversations")["rows"][0]["tags"]) == ["future work", "second"]


with ExitStack() as stack:
    endpoint = f"unix://{execution}"
    server = stack.enter_context(subprocess.Popen(
        ["rex", "server", "run", "--listen", endpoint, "--config", str(home / "init.lua"),
         "--state-dir", str(home / "state"), "--restore=true", "--log-level", "error"],
        env=dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(home), XDG_STATE_HOME=str(home),
                 XDG_RUNTIME_DIR=str(home), REX_SERVER=endpoint, PATH=f"{home}:{os.environ['PATH']}")))
    stack.callback(server.terminate)
    wait_for(execution.exists, True)
    wait_for_agents(execution)
    host = f'rex.host({{label="execution",endpoint="{endpoint}"}})\n'
    owner_execution = work / "owner-execution.sock"
    owner_execution.symlink_to(execution)
    (work / "remote.lua").write_text(host.replace(endpoint, f"unix://{owner_execution}") + init)
    owner_route = work / "owner.sock"
    owner_route.symlink_to(remote)
    direct = work / "direct.sock"
    direct.symlink_to(execution)
    settings = work / "agents/settings.lua"
    settings.chmod(0o600)
    settings.write_text('return { hosts = { exclude = { "skip" } } }')
    host = host.replace("execution", "skip", 1) + host.replace(endpoint, f"unix://{direct}")
    (work / "server.lua").write_text(f'rex.host({{label="owner",endpoint="unix://{owner_route}"}})\n' + host + init)
    for sock in remote, local:
        cli(sock, "config", "reload")
        wait_for_agents(sock)
    remote_project = home / "workspace"
    remote_project.mkdir()
    owner = cli(remote, "new", "--shell=none", "--", "cat")
    tab = json.loads(cli(remote, "window", "new", "-s", owner, "--host", "execution", "--focus=false", "--cwd", str(remote_project),
        "--json", "--shell=none", "--", "bash", "--norc", "--noprofile"))
    command = [str(binary), str(Path(__file__).resolve().with_name("conversations.py")), "fixture", "codex", one, ""]
    owner_execution.unlink()
    cli(remote, "send", "-s", owner, "-b", tab["block_ids"][0], "--submit", "PATH=" + str(binary.parent) + ":$PATH " + shlex.join(command))
    execution_sid, stored, execution_block = panel(execution)
    wait_for(lambda: len(stored("list_conversations")["rows"]), 1)
    assert not stored("list_conversations")["rows"][0].get("owner_host_id")
    owner_execution.symlink_to(execution)
    # No owner block is open. Recovery needs to retry without another report.
    owner_host = api(remote, "server.status")["host_id"]
    wait_for(lambda: stored("list_conversations")["rows"][0].get("owner_host_id"), owner_host, attempts=120)
    owner_sid, owned, owner_panel = panel(remote)
    sid, call, panel_id = panel(local)
    client = Client(stack, local)
    client.attach(sid)

    def select(call=call, client=client, sid=sid):
        rows = call("list_agents")["rows"]
        if any(row.get("window_id") and row.get("server") == "owner" for row in rows):
            client.press(sid, "g")
            client.receive("client.key")
            for row in rows:
                if row.get("server") == "owner":
                    break
                client.press(sid, "j")
                client.receive("client.key")
            return call("get_selection")["row"]

    wait_for(lambda: (select() or {}).get("conversation_id"), one)
    wait_for(lambda: len(stored("list_conversations")["rows"]), 1)
    wait_for(lambda: [row.get("server") for row in call("list_agents")["rows"]], ["owner"])
    owner_host = api(remote, "server.status")["host_id"]
    wait_for(lambda: stored("list_conversations")["rows"][0].get("owner_host_id"), owner_host)
    assert stored("list_conversations")["rows"][0]["owner_session_id"] == owner
    edit(client, sid, "future work")
    wait_for(lambda: call("get_selection")["row"].get("tags"), ["future work"])
    assert stored("list_conversations")["rows"][0]["tags"] == ["future work"]
    for observer_panel in stored, owned:
        wait_for(lambda: (observer_panel("list_agents")["rows"] or [{}])[0].get("tags"), ["future work"])
    assert not owned("list_conversations")["rows"]
    assert not call("list_conversations")["rows"]
    second_sid, other, _ = panel(local)
    second = Client(stack, local, "other Mac")
    second.attach(second_sid)
    wait_for(lambda: (select(other, second, second_sid) or {}).get("tags"), ["future work"])
    with ThreadPoolExecutor(2) as pool:
        first = pool.submit(edit, client, sid, "first")
        next_edit = pool.submit(edit, second, second_sid, "second")
        first.result()
        next_edit.result()
    expected = ["first", "future work", "second"]
    wait_for(lambda: sorted(stored("list_conversations")["rows"][0]["tags"]), expected)
    for reader in call, other:
        wait_for(lambda: sorted(reader("get_selection")["row"].get("tags", [])), expected)

    def refused():
        client.press(sid, "t")
        client.receive("client.key")
        wait_for(lambda: "Tagging unavailable" in cli(local, "capture", "-s", sid, "-b", panel_id), True)
        assert call("get_selection")["can_jump"]

    direct.unlink()
    call("refresh")
    wait_for(lambda: call("list_agents")["unreachable"].get("execution"), True)
    refused()
    assert sorted(stored("list_conversations")["rows"][0]["tags"]) == expected
    direct.symlink_to(execution)
    wait_for(lambda: bool(call("list_agents")["unreachable"]), False)
    # Save the checklist through the owner on the separate execution host.
    for key, char, mods in (("key_t", "T", "shift"), ("tab", "\t", "")):
        client.send("client.key", session_id=sid, key=dict(
            key=key, action="press", text=char, mods=mods, consumed_mods="",
            unshifted_codepoint=ord(char.lower()), composing=False,
        ))
        client.receive("client.key")
    client.press(sid, "\r")
    client.receive("client.key")
    wait_for(lambda: sorted(call("get_selection")["row"].get("tags", [])), ["future work", "second"])
    assert not owned("list_conversations")["rows"]
    assert not call("list_conversations")["rows"]
    assert "future work" not in (work / "arguments").read_text()

    def send(text):
        cli(remote, "send", "-s", owner, "-b", tab["block_ids"][0], "--submit", text)

    owner_route.unlink()
    call("refresh")
    wait_for(lambda: call("list_agents")["unreachable"].get("owner"), True)
    call("toggle_parked")
    rows = call("list_agents")["rows"]
    assert len(rows) == 1 and rows[0]["server"] == "owner" and rows[0]["unreachable"]
    assert rows[0]["conversation_id"] == one and rows[0]["block_id"] == tab["block_ids"][0]
    owner_route.symlink_to(remote)
    wait_for(lambda: bool(call("list_agents")["unreachable"]), False)
    send("clear")
    send("exit")
    wait_for(lambda: stored("list_conversations")["rows"][0].get("parked"), True)
    wait_for(lambda: [(row["group"], row["host"]) for row in call("list_agents")["rows"]], [("Parked", "execution")])
    client.press(sid, "g")
    client.receive("client.key")
    edit(client, sid, "parked tag")
    wait_for(lambda: sorted(stored("list_conversations")["rows"][0]["tags"]), ["future work", "parked tag", "second"])
    wait_for(lambda: call("get_selection")["row"].get("owner_session_id"), owner)
    wait_for(lambda: sorted(call("get_selection")["row"]["tags"]), ["future work", "parked tag", "second"])
    edit(client, sid, "parked tag")
    wait_for(lambda: sorted(call("get_selection")["row"]["tags"]), ["future work", "second"])

    # Enter on an execution-host row should select the placed tab in the
    # invoking app. Another app on the owner must receive no session.select.
    receiver = Client(stack, remote)
    receiver.attach(owner)
    observer = Client(stack, remote, "other Mac")
    observer.attach(owner)
    original_tab = api(remote, "session.view", session_id=owner)["active_window_id"]
    assert Path(call("get_selection")["row"]["cwd"]).samefile(remote_project)
    native = home / "codex"
    native.write_text(f"""#!{os.environ['SHELL']}
[ . -ef {shlex.quote(str(remote_project))} ] && [ "$HOME" -ef "{home}" ] || exit 2
[ "$#" = 2 ] && [ "$1" = resume ] && [ "$2" = "{one}" ] || exit 3
[ ! -e "$HOME/empty" ] || exit 1
while [ -e "$HOME/delay" ]; do sleep 0.05; done
PATH={shlex.quote(str(binary.parent))}:$PATH exec {shlex.join(command)}
""")
    native.chmod(0o700)

    # Even on the execution server, the detached session is not a fallback.
    backing = Client(stack, execution)
    backing.attach(execution_sid)
    stored("toggle_parked")
    wait_for(lambda: [r["group"] for r in stored("list_agents")["rows"]], ["Parked"])
    backing.press(execution_sid, "g")
    backing.receive("client.key")
    backing.press(execution_sid)
    backing.receive("client.key")
    wait_for(lambda: "Cannot verify owner" in cli(execution, "capture", "-s", execution_sid, "-b", execution_block), True)

    def screen():
        return cli(local, "capture", "-s", sid, "-b", panel_id)

    def rejected(reason):
        client.press(sid)
        client.receive("client.key")
        wait_for(lambda: reason in screen() and "Enter Retry" in screen(), True, attempts=330)
        row = call("get_selection")["row"]
        assert row["parked"] and sorted(row["tags"]) == ["future work", "second"]
        assert row["owner_session_id"] == owner and row["conversation_id"] == one

    initial = api(remote, "session.list_blocks", session_id=owner)["blocks"]
    owner_route.unlink()
    call("refresh")
    wait_for(lambda: call("list_agents")["unreachable"].get("owner"), True)
    rejected("owner")
    owner_route.symlink_to(remote)
    wait_for(lambda: bool(call("list_agents")["unreachable"]), False)
    moved = work / "moved"
    remote_project.rename(moved)
    rejected("Directory unavailable")
    assert "execution" in screen() and str(remote_project) in screen().replace("\n", "")
    moved.rename(remote_project)
    assert api(remote, "session.list_blocks", session_id=owner)["blocks"] == initial
    (home / "empty").touch()
    rejected("confirm native resume")
    (home / "empty").unlink()

    # The new agent has not reported its ID when a second server resumes.
    competing = Client(stack, remote, "other Rex")
    competing.attach(owner_sid)
    owned("toggle_parked")
    wait_for(lambda: [r["group"] for r in owned("list_agents")["rows"]], ["Parked"])
    owned("select_first")
    before = len(api(remote, "session.list_blocks", session_id=owner)["blocks"])
    (home / "delay").touch()
    client.press(sid)
    client.receive("client.key")
    try:
        wait_for(lambda: len(api(remote, "session.list_blocks", session_id=owner)["blocks"]), before + 1)
    except AssertionError:
        print(screen())
        raise
    competing.press(owner_sid)
    competing.receive("client.key")
    wait_for(lambda: "Already resuming" in cli(remote, "capture", "-s", owner_sid, "-b", owner_panel), True)
    assert len(api(remote, "session.list_blocks", session_id=owner)["blocks"]) == before + 1
    owned("dismiss")
    owned("toggle_parked")
    (home / "delay").unlink()
    wait_for(lambda: (call("list_agents")["rows"] or [{}])[0].get("server"), "owner")
    resumed = call("list_agents")["rows"][0]
    assert resumed["session_id"] == owner and resumed["conversation_id"] == one
    request = receiver.receive("client_perform_requested")
    receiver.send("client.reply", call_id=request["call_id"],
                  error=dict(code="refused", message="Remote Control disabled"))
    try:
        wait_for(lambda: "Check Remote Control" in screen(), True)
    except AssertionError:
        print(screen(), call("get_selection"))
        raise
    # session.select is app-specific. A shared session.focus_block would
    # also change the active tab for observers viewing this session.
    observer.send("session.view", session_id=owner)
    view = observer.receive("session.view")
    assert view["active_window_id"] == original_tab
    assert next(w for w in view["windows"] if w["window_id"] == resumed["window_id"])["focused_block_id"] == resumed["block_id"]
    call("dismiss")
    client.press(sid)
    receiver.accept_selection(owner, resumed["window_id"])
    client.receive("client.key")
    client.send("client.action", session_id=owner, action="return_to_agents",
                server="owner", servers=[dict(name="owner", id="remote")])
    result = client.receive("client.action")
    origin = api(local, "session.describe_block", session_id=sid, block_id=panel_id)["block"]
    assert result["client_actions"] == [
        dict(action="session.select", args=dict(session_id=sid, window_id=origin["window_id"]))]
    cli(remote, "send", "-s", owner, "-b", resumed["block_id"], "--submit", "exit")
    wait_for(lambda: [r["group"] for r in call("list_agents")["rows"]], ["Parked"])

    wait_for(lambda: call("list_agents")["rows"][0].get("owner_session_id"), owner)
    cli(remote, "session", "kill", owner)
    client.press(sid, "g")
    client.receive("client.key")
    client.press(sid)
    client.receive("client.key")
    wait_for(lambda: (call("list_agents")["rows"] or [{}])[0].get("server"), "owner")
    resumed = call("list_agents")["rows"][0]
    assert resumed["session_id"] != owner and resumed["conversation_id"] == one
    owner = resumed["session_id"]
    receiver.accept_selection(owner, resumed["window_id"])
    receiver.attach(owner)
    receiver.check_focus(owner, resumed["window_id"], resumed["block_id"])
    assert len(api(remote, "session.list_blocks", session_id=owner)["blocks"]) == 1
    wait_for(lambda: (select() or {}).get("conversation_id"), one)
    client.press(sid)
    receiver.accept_selection(owner, resumed["window_id"])
    client.receive("client.key")
    assert len(api(remote, "session.list_blocks", session_id=owner)["blocks"]) == 1
    cli(remote, "send", "-s", owner, "-b", resumed["block_id"], "--submit", "exit")
    wait_for(lambda: [r["group"] for r in call("list_agents")["rows"]], ["Parked"])

    # With Agents on the owner itself, only execution is remote.
    receiver.attach(owner_sid)
    owned("toggle_parked")
    wait_for(lambda: [r["group"] for r in owned("list_agents")["rows"]], ["Parked"])
    receiver.press(owner_sid, "g")
    receiver.receive("client.key")
    receiver.press(owner_sid)
    receiver.receive("client.key")
    wait_for(lambda: [r["group"] for r in owned("list_agents")["rows"]], ["Idle"])
    resumed = owned("list_agents")["rows"][0]
    receiver.accept_selection(owner, resumed["window_id"])
    cli(remote, "send", "-s", owner, "-b", resumed["block_id"], "--submit", "exit")
    wait_for(lambda: [r["group"] for r in call("list_agents")["rows"]], ["Parked"])

    # The same ID on the client machine is a separate conversation.
    shell = cli(local, "new", "--cwd", str(project), "--shell=none", "--", "bash", "--norc", "--noprofile")
    report = "PATH=" + str(binary.parent) + ":$PATH " + shlex.join(command)
    cli(local, "send", "-s", shell, "--submit", report)
    wait_for(lambda: [(row["host"], row["group"]) for row in call("list_agents")["rows"]],
             [("local", "Idle"), ("execution", "Parked")])
    wait_for(lambda: [row["conversation_id"] for row in call("list_conversations")["rows"]], [one])
    cli(local, "send", "-s", shell, "--submit", "exit")
    wait_for(lambda: sorted(row["host"] for row in call("list_agents")["rows"] if row.get("parked")),
             ["execution", "local"])
    assert not call("list_conversations")["rows"][0].get("tags")
    # Native resume in another tab replaces only the execution host's row.
    tab = json.loads(cli(remote, "window", "new", "-s", owner, "--host", "execution", "--focus=false",
        "--json", "--shell=none", "--", "bash", "--norc", "--noprofile"))
    send(report)
    wait_for(lambda: [(row["host"], row["group"]) for row in call("list_agents")["rows"]],
             [("execution", "Idle"), ("local", "Parked")])
    call("toggle_parked")
    wait_for(lambda: (select() or {}).get("conversation_id"), one)
    reuse_suggestion()
    wait_for(lambda: (select() or {}).get("conversation_id"), one)

    # Remove only the execution plugin. Keep its terminal and the owner's tab.
    (home / "init.lua").write_text("")
    cli(execution, "config", "reload")
    call("refresh")
    wait_for(lambda: call("get_selection")["row"].get("tags"), None)
    refused()
    client.press(sid)
    receiver.accept_selection(owner, tab["window_id"])
    client.receive("client.key")
    receiver.check_focus(owner, tab["window_id"], tab["block_ids"][0])
