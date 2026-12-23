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
function local_rex() {
    rex --autostart=false -S "$socket" "$@"
}

touch "$work/init.lua"
mkdir "$work/agents"
cp agents/*.lua "$work/agents/"
rex server run --listen "$socket" --state-dir "$work/state" --restore=false \
    --config "$work/init.lua" --log-level error >"$work/server.log" 2>&1 &
pid=$!
for _ in {1..100}; do
    if local_rex session ls -q >/dev/null 2>&1; then break; fi
    sleep .05
done
source_info=$(local_rex new Source --json --shell=none -- bash -c 'read -r -n 1; echo input; cat')
session=$(jq -r .session_id <<<"$source_info")
target=$(jq -r '.initial_windows[0].block_ids[0]' <<<"$source_info")
cat >"$work/agents/target.lua" <<LUA
return { label = "Narrow target", session_id = "$session", block_id = "$target" }
LUA
cp examples/init.lua "$work/init.lua"
local_rex config reload >/dev/null
for _ in {1..50}; do
    if local_rex block types --json | jq -e 'any(.creators[].flavors[]; .flavor == "com.junr03.agents")' >/dev/null; then break; fi
    sleep .05
done
agents=$(local_rex block new -s Source com.junr03.agents)
local_rex block call -s Source -b "$agents" resize '{"columns":16,"rows":2}' >/dev/null
for _ in {1..50}; do
    row=$(local_rex capture -s Source -b "$agents" --trim)
    if [[ "$row" == *'Narrow target'* ]]; then break; fi
    sleep .05
done
[[ "$row" == *'Narrow target'* && "$row" != *$'\n'* ]] || { echo "Unexpected row: $row"; exit 1; }

enter='{"key":{"key":"enter","action":"press","text":"\r","mods":"","consumed_mods":"","unshifted_codepoint":13,"composing":false}}'
local_rex api call -s "$session" client.key "$enter" | jq -e .handled
local_rex api call -s "$session" session.view | jq -e --arg id "$target" '
    (.windows | length) == 1 and .windows[0].focused_block_id == $id'
[[ -z $(local_rex capture -s Source -b "$target" --trim) ]]
# A real Enter in a regular terminal still passes through to the program.
local_rex api call -s "$session" client.key "$enter" | jq -e '.handled == false'
for _ in {1..50}; do
    output=$(local_rex capture -s Source -b "$target" --trim)
    if [[ "$output" == *input* ]]; then break; fi
    sleep .05
done
[[ "$output" == *input* ]]
# A second tab with another Agents instance must activate the destination tab.
local_rex window new -s Source Second --shell=none -- cat >/dev/null
local_rex block new -s Source com.junr03.agents >/dev/null
local_rex api call -s "$session" client.key "$enter" | jq -e .handled
local_rex api call -s "$session" session.view | jq -e --arg id "$target" '
    .active_window_id as $tab | (.windows | length) == 2 and
    any(.windows[]; .window_id == $tab and .focused_block_id == $id)'

# A client on a different session must receive session.select.
local_rex new Other --shell=none -- cat >/dev/null
local_rex block new -s Other com.junr03.agents >/dev/null
local_rex split -s Source --shell=none -- cat >/dev/null
echo "rex.host({ label = 'execution', endpoint = '$socket' })" >"$work/remote.lua"
remote="unix://$work/remote.sock"
rex server run --listen "$remote" --state-dir "$work/remote-state" --restore=false \
    --config "$work/remote.lua" --log-level error >"$work/remote.log" 2>&1 &
second=$!
for _ in {1..100}; do
    if rex --autostart=false -S "$remote" session ls -q >/dev/null 2>&1; then break; fi
    sleep .05
done
python3 tests/client.py "$work" "$target"
