"""Probe Rex Lua pointer support. Run with bash tests/jump.sh pointer."""

import json
from contextlib import ExitStack

from client import Client, cli, flavor, local, wait_for, work


(work / "server.lua").write_text(f'rex.plugin({{name="{flavor}",module="pointer"}})\n')
(work / "pointer.lua").write_text("""
local function record(b, event)
    table.insert(b.cache.events, event)
end
rex.block_type({
    name = "com.junr03.agents",
    title = "Pointer probe",
    create = function(b) b.cache.events = {} end,
    draw = function(b, f) f:print(1, 1, "Probe") end,
    mouse_tracking = true, mouse_reporting = true, enable_mouse = true, mouse_mode = "normal",
    key = record, mouse = record, wheel = record, event = record,
    methods = { received = function(b) return { events = b.cache.events } end },
})
""")
cli(local, "config", "reload")
session = cli(local, "new", "--shell=none", "--", "cat")
block = cli(local, "block", "new", "-s", session, flavor, json.dumps(dict(
    mouse=True, mouse_tracking=True, mouse_reporting=True, enable_mouse=True, mouse_mode="normal",
)))
terminal = cli(local, "split", "-s", session, "--shell=none", "--", "bash", "-c",
               r'stty raw -echo; printf "\033[?1000h\033[?1006h"; cat >"$HOME/received"')
received = work / "received"
wait_for(received.exists, True)

with ExitStack() as stack:
    client = Client(stack, local)
    client.attach(session)

    def send(target, kind, **payload):
        client.send("block.event", session_id=session, block_id=target,
                    event=dict(type=kind, payload=payload))
        client.receive("block.event")

    for target in (terminal, block):
        for _ in range(2):
            for action in ("press", "release"):
                send(target, "mouse", action=action, button="left", x=10, y=2)
        send(target, "wheel", x=10, y=2, delta_y=1)
    wait_for(received.read_bytes, b"\033[<0;11;3M\033[<0;11;3m" * 2 + b"\033[<65;11;3M")
    send(block, "key", action="press", key="key_j", text="j")
    result = json.loads(cli(local, "block", "call", "-s", session, "-b", block, "received"))
    print("Lua callback events:", result["events"])
    assert any(event.get("key") == "j" for event in result["events"])
