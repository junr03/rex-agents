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
    REX_SERVER="unix://$work/$name.sock" "$REX_TEST_CLI" server run --listen "unix://$work/$name.sock" --state-dir "$work/$name-state" \
        --restore="$restore" --config "$work/$name.lua" --log-level error >"$work/$name.log" 2>&1 &
    server_pid=$!
}

touch "$work/server.lua"
# Count only CLI launches from the hosting server, not the test driver.
mkdir "$work/bin"
export REX_TEST_CLI
REX_TEST_CLI=$(command -v rex)
printf '#!%s\n' "$SHELL" > "$work/bin/rex"
cat >> "$work/bin/rex" <<'EOF'
echo jump >> "$HOME/launches"
printf '%s\n' "$@" >> "$HOME/arguments"
exec "$REX_TEST_CLI" "$@"
EOF
chmod +x "$work/bin/rex"
driver=${1:-client}
restore=false
if [[ "$driver" == parked ]]; then restore=true; fi
if [[ "$driver" == resume ]]; then restore=true; fi
if [[ "$driver" == conversations || "$driver" == tags || "$driver" == remote_tags || "$driver" == park ]]; then
    restore=true
    for agent in codex claude; do
        cp -L "$(python3 -c 'import sys; print(sys.executable)')" "$work/bin/$agent"
        chmod 700 "$work/bin/$agent"
    done
fi
if [[ "$driver" == install ]]; then
    sh "${REX_AGENTS_DIST:-.}/install.sh" "$work/server.lua"
else
    mkdir "$work/agents"
    cp "${REX_AGENTS_DIST:-.}"/agents/*.lua "$work/agents/"
fi
if [[ "$driver" == client ]]; then cp -f examples/prototype.lua "$work/agents/init.lua"; fi
if [[ "$driver" == remote_tags ]]; then
    touch "$work/remote.lua"
else
    echo "rex.host({ label = 'execution', endpoint = '$socket' })" >"$work/remote.lua"
fi
if [[ "$driver" == servers ]]; then
    # A GUI-launched server may have a PATH without the Rex CLI.
    mkdir "$work/limited"
    for tool in bash cat; do ln -s "$(command -v "$tool")" "$work/limited/$tool"; done
    chmod u+w "$work/agents/settings.lua"
    printf 'return { rex_executable = "%s" }\n' "$REX_TEST_CLI" > "$work/agents/settings.lua"
    PATH="$work/limited" start_server server
else
    PATH="$work/bin:$PATH" start_server server
fi
pid=$server_pid
if [[ "$driver" == remote_tags ]]; then
    mkdir "$work/owner"
    HOME="$work/owner" start_server remote
else
    start_server remote
fi
second=$server_pid
for name in server remote; do
    for _ in {1..100}; do
        if rex --autostart=false -S "unix://$work/$name.sock" session ls -q >/dev/null 2>&1; then break; fi
        sleep .05
    done
done
python3 -B "tests/$driver.py" "$work"
if [[ "$driver" == conversations || "$driver" == tags ]]; then
    kill "$pid"
    wait "$pid" || true
    PATH="$work/bin:$PATH" start_server server
    pid=$server_pid
    for _ in {1..100}; do
        if rex --autostart=false -S "$socket" session ls -q >/dev/null 2>&1; then break; fi
        sleep .05
    done
    python3 -B "tests/$driver.py" "$work" restarted
fi
