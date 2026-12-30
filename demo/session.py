"""Drive the installed block using a private Rex control socket."""

import json
import os
import signal
import subprocess
import sys
import time
from contextlib import ExitStack
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tests"))
from client import Client, api, cli, flavor, local, wait_for, wait_for_agents, work

projects = [
    ("Compass", "Map keyboard shortcuts", "map-editor", "codex", "idle"),
    ("Lighthouse", "Review contrast", "design-system", "claude", "blocked"),
    ("Waypoint", "Index walking routes", "routing", "codex", "working"),
    ("Atlas", "Export trail notes", "field-guide", "claude", "done"),
]


def start(stack, mode):
    if (work != Path.home() or os.environ.get("REX_SERVER") != f"unix://{local}"
            or local.exists() or any(k in os.environ for k in ("DEMO_CANARY", "REX_BLOCK", "REX_CONFIG"))):
        sys.exit("Use demo/run.sh to create a fresh demo environment.")
    server = subprocess.Popen([
        "rex", "server", "run", "--listen", f"unix://{local}", "--state-dir", str(work / "state"),
        "--restore=true", "--config", str(work / "server.lua"), "--log-level", "error",
    ], cwd=work, stdout=subprocess.DEVNULL)
    stack.callback(server.wait)
    stack.callback(server.terminate)
    wait_for(local.exists, True)
    wait_for_agents(local)
    assert not api(local, "session.list").get("sessions")
    assert not api(local, "hosts.list").get("hosts")
    origin = cli(local, "new", "Agents", "--cwd", str(work), "--shell=none", "--", "cat")
    block = cli(local, "block", "new", "-s", origin, flavor)

    def call(method, **kwargs):
        return json.loads(cli(local, "block", "call", "-s", origin, "-b", block, method, json.dumps(kwargs)))

    for i, (label, title, folder, name, state) in enumerate(projects):
        project = work / folder
        project.mkdir()
        identity = f"01932ae3-1cb4-7ac7-a444-ce309208418{i}"
        session = cli(local, "new", label, "--window", title, "--cwd", str(project),
                      "--shell=none", "--", "bash", "--noprofile", "--norc")
        pane = api(local, "session.list_blocks", session_id=session)["blocks"][0]["block_id"]
        verb = "resume" if name == "codex" else "--resume"
        cli(local, "send", "-s", session, "-b", pane, "--submit",
            f"{work}/bin/{name} {verb} {identity} {state}")
        wait_for(lambda: any(r.get("conversation_id") == identity for r in call("list_agents")["rows"]), True)
        if i == 0:
            owner, target, key = session, pane, identity
    call("select", session_id=owner, block_id=target)
    if mode.startswith("picker"):
        # Seed a vocabulary through the same tag editor used by real clients.
        with ExitStack() as seed:
            editor = Client(seed, local, "Seed tags")
            editor.attach(origin)
            for char in "gtresearch\rtfuture work\rtfollow up\rtdesign\r":
                editor.press(origin, char)
                editor.receive("client.key")
            wait_for(lambda: len(call("get_selection")["row"].get("tags", [])), 4)
        call("select", session_id=owner, block_id=target)

    if mode in ("serve", "picker-serve"):
        print(f"Demo server   unix://{local}\nAgents session   {origin}\nPress Ctrl-C to stop.", flush=True)
        raise SystemExit(server.wait())

    client = Client(stack, local, "Demo")
    client.attach(origin)
    call("resize", columns=76, rows=20)

    def screen(session=origin, pane=block):
        return cli(local, "capture", "--format=vt", "-s", session, "-b", pane, "--trim")

    def display(frame, caption):
        # Keep captions outside the captured block. Erase the rest of each row
        # so a shorter line cannot leave stale text behind.
        lines = frame.splitlines()
        output = ["", "   \033[1;36mREX   /   AGENTS\033[0m" + " " * 44 + "\033[2mSYNTHETIC DEMO\033[0m", ""]
        output += ["   " + line for line in lines] + [""] * (20 - len(lines))
        output += ["", "   \033[1;36m›\033[0m  " + caption]
        print("\033[?25l\033[H" + "\033[0m\033[K\r\n".join(output) + "\033[0m\033[J", end="", flush=True)

    def show(caption, seconds=2, session=origin, pane=block):
        deadline = time.monotonic() + seconds
        previous = None
        while True:
            frame = screen(session, pane)
            if mode in ("check", "picker-check", "picker-fallback"):
                return
            if frame != previous:
                display(frame, caption)
                previous = frame
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                return
            time.sleep(min(remaining, 0.1))

    def type_keys(text, caption):
        for char in text:
            client.press(origin, char)
            client.receive("client.key")
            show(caption, 0.12)

    def tagged(group):
        return [(r.get("conversation_id"), r.get("tags")) for r in call("list_agents")["rows"]
                if r["group"] == group] == [(key, ["future work"])]

    if mode.startswith("picker"):
        from picker import explore
        explore(client, origin, call, screen, show, type_keys, mode)
        return

    if mode in ("help", "check"):
        if mode == "help":
            show("Compass is selected. Press ? for shortcuts.")
        type_keys("?", "?    Open help below the list")
        wait_for(lambda: "Navigation" in screen() and "Compass" in screen(), True)
        show("Browse shortcuts without losing the selected conversation.", 3)
        type_keys("/tag\r", "/    Find shortcuts by key or description")
        wait_for(lambda: "Manage tags" in screen() and "Navigation" not in screen(), True)
        show("Only matching shortcuts remain. The agent list stays unfiltered.", 2.5)
        type_keys("?", "?    Close help")
        wait_for(lambda: "Close help" not in screen(), True)
        assert call("get_selection")["row"]["block_id"] == target
        show("Back on Compass.")
        if mode == "help":
            return

    show("Start with an idle Codex conversation.")
    type_keys("tfuture work\r", "t    Add a tag to Compass")
    wait_for(lambda: tagged("Idle"), True)
    show("The tag stays on the conversation. Its status is still Idle.")
    cli(local, "send", "-s", owner, "-b", target, "/exit")
    wait_for(lambda: "/exit" in screen(owner, target), True)
    show("Quit manually in the demo agent’s terminal.", 2, owner, target)
    cli(local, "send-key", "-s", owner, "-b", target, "enter")
    wait_for(lambda: "Parked" in screen(), True)
    show("After /exit in Codex, the conversation moves to Parked.", 2.5)
    type_keys('/tag:"future work"\r', "/    Find a whole tag, including collapsed conversations")
    wait_for(lambda: tagged("Parked"), True)
    type_keys("j", "Select the matching conversation.")
    wait_for(lambda: call("get_selection")["row"]["conversation_id"], key)
    show("Enter    Resume in a new tab in Compass")
    client.press(origin)

    def tabs():
        return api(local, "session.list_blocks", session_id=owner)["blocks"]

    wait_for(lambda: len(tabs()), 2)
    new = next(b for b in tabs() if b["block_id"] != target)
    client.accept_selection(owner, new["window_id"])
    client.receive("client.key")
    client.attach(owner)
    wait_for(lambda: tagged("Idle"), True)
    wait_for(lambda: "Resumed conversation " + key in screen(owner, new["block_id"]), True)
    assert "map-editor" in screen(owner, new["block_id"])
    show("The demo agent received the original ID in the original directory.", 2.5, owner, new["block_id"])
    client.send("client.action", session_id=owner, action="return_to_agents")
    client.accept_selection(origin, api(local, "session.view", session_id=origin)["active_window_id"])
    client.receive("client.action")
    wait_for(lambda: call("get_selection")["row"]["block_id"], new["block_id"])
    show("Back in Agents, the live conversation still has its tag.", 3)


if __name__ == "__main__":
    mode = sys.argv[2] if len(sys.argv) > 2 else "serve"
    if len(sys.argv) > 3 or mode not in ("check", "tour", "help", "serve", "picker", "picker-serve", "picker-check", "picker-fallback"):
        sys.exit("Use demo/run.sh [serve|tour|help|check] or demo/native.sh for the picker.")
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    try:
        with ExitStack() as stack:
            start(stack, mode)
    except KeyboardInterrupt:
        if mode not in ("serve", "picker-serve"):
            sys.exit(130)
    finally:
        if mode in ("tour", "help", "picker"):
            print("\033[?25h")
