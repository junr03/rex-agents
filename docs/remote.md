# Jump across machines

1. [Install Agents](install.md) on your Mac. Connect the same app to its
   local Rex server and the registered server that owns the session.
2. Press `/`, type the machine name and press Enter to apply the filter.
   Select with the arrows and press Enter to jump.
   Rex opens the owning session even if the agent runs on a third machine.
3. Use [Return](return.md#return-across-servers) to go back.

## Automatic matching

Keep `return {}` in `agents/routes.lua` for a local Unix socket and remote
Tailscale connection. Agents matches the account and node, then the app
name, platform and label. Two local sockets can use user and process IDs.
Agents checks again after reconnects. A label alone is insufficient.

## Troubleshooting

- **Unreachable host** — Try `rex -S HOST server status`. If it works, the GUI
  server may have a different PATH. Add `rex_executable = "/opt/homebrew/bin/rex"`
  to the installed `agents/settings.lua` table using your actual absolute
  path. Run `rex config reload`. Discovery, jumps and Return share this path.
  Stale rows remain during reconnects. Press `r` to refresh.
- **App mismatch** — Check both connections, disconnect duplicates or
  [pair the app explicitly](methods.md#pair-remote-apps).
- **Detached pane** — Place it in a tab.
- **Selection refused** — Check app permissions. Agents leaves Remote Control
  unchanged. Whether Rex requires it remains unverified.
