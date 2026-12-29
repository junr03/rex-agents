# Record Agents with synthetic conversations

From the checkout on Linux, run

```sh
nix develop .#record -c bash demo/record.sh ../agents-demo.mp4
```

Choose a new filename on each run. The recorder saves a silent H.264 video
locally. It works on a headless machine. It starts a private Xvfb display
and records one xterm by window ID. The terminal shows the live output of
`rex capture --format=vt` for the demo block and the two demo terminals.
The heading and captions sit outside the Rex content.

The tour tags an idle conversation, types `/exit` in its terminal, finds it
with `tag:"future work"` while Parked is collapsed, resumes it in a new tab
and returns to Agents. It checks the ID, project directory and tag across
the transition. This demonstrates manual exit. Automatic quit is
[future work](park.md).

## Try it without recording

```sh
# Watch in a terminal at least 82 columns wide and 26 rows high.
nix develop -c bash demo/run.sh tour

# Exercise the same actions without the viewing pauses.
nix develop -c bash demo/run.sh check

# Keep the seeded server running until Ctrl-C.
nix develop -c bash demo/run.sh serve
```

For manual exploration, connect a Rex client to the printed Unix socket
and open the Agents session. From a second shell you can inspect just the
demo with `rex --autostart=false -S unix:///…/server.sock ls`, substituting
the printed address. Keep recordings on the dedicated display.

## What runs

Every invocation starts a fresh Rex server with a temporary home, config,
state directory and Unix socket. It loads the checkout's plugin with local
discovery only. The server inherits an allowlist of environment variables
and tools. The only Codex and Claude executables on its PATH are disposable
reporters. They emit program status and trusted resume records using the
demo server's token. They never call a model or open an agent account.

The tour uses the [test control client](../../tests/client.py) to press keys
and acknowledge tab changes. The plugin handles discovery, editing, storage,
search and launch. The video cannot verify native Mac window focus or an
agent's ability to restore a real transcript.

## Record another feature

Edit the project list and tour in [session.py](../../demo/session.py).
Use `type_keys` for block input and `show` for a caption with the live
block or a specific demo terminal. Wait for observable results through Rex
before advancing. Keep synthetic process behavior in
[agent.py](../../demo/agent.py). Run `check` first, then record and watch
the video. The Nix check runs the scenario with deliberately invalid
inherited Rex settings. It does not capture or publish video.
