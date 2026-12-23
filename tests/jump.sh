#!/usr/bin/env bash
set -euo pipefail

# Keep the preview server, its shells and the CLI away from the user's Rex state.
work=$(mktemp -d)
function cleanup() {
    for server in "${pid:-}" "${second:-}"; do
        if [[ -n "$server" ]]; then
            kill "$server" 2>/dev/null || true
            wait "$server" || true
        fi
    done
    rm -rf "$work"
}
trap cleanup EXIT
export HOME="$work" XDG_RUNTIME_DIR="$work" XDG_CONFIG_HOME="$work" XDG_STATE_HOME="$work"
unset REX_SESSION REX_SERVER REX_CLIENT REX_BLOCK REX_CONFIG
export SHELL
SHELL=$(command -v bash)
socket="unix://$work/server.sock"
function start_server() {
    local name=$1
    rex server run --listen "unix://$work/$name.sock" --state-dir "$work/$name-state" \
        --restore=false --config "$work/$name.lua" --log-level error >"$work/$name.log" 2>&1 &
    server_pid=$!
}

touch "$work/server.lua"
mkdir "$work/agents"
cp agents/*.lua "$work/agents/"
echo "rex.host({ label = 'execution', endpoint = '$socket' })" >"$work/remote.lua"
start_server server
pid=$server_pid
start_server remote
second=$server_pid
for name in server remote; do
    for _ in {1..100}; do
        if rex --autostart=false -S "unix://$work/$name.sock" session ls -q >/dev/null 2>&1; then break; fi
        sleep .05
    done
done
python3 tests/client.py "$work"
