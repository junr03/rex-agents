#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${NIX_BUILD_TOP:-/tmp}/rex-demo.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin" "$work/reporters"
# Even a missing fixture must never fall through to the user's coding agent.
for name in bash cat mkdir rmdir sleep rex test; do
    ln -s "$(type -P "$name")" "$work/bin/$name"
done
for name in codex claude; do
    cp -L "$(python3 -c 'import sys; print(sys.executable)')" "$work/reporters/$name"
    chmod 700 "$work/reporters/$name"
    cat > "$work/bin/$name" <<EOF_AGENT
#!$work/bin/bash
export PATH="$work/reporters:$work/bin"
exec "$work/reporters/$name" "$work/agent.py" "$name" "\$@"
EOF_AGENT
    chmod 700 "$work/bin/$name"
done
cp demo/agent.py "$work/"
mkdir "$work/agents"
cp agents/*.lua "$work/agents/"
if [[ ${1:-} == picker* ]]; then
    mv "$work/agents/input.lua" "$work/agents/inline.lua"
    cp demo/picker.lua "$work/agents/input.lua"
fi
rm "$work/agents/settings.lua"
echo 'return { hosts = { include = { "local" } } }' > "$work/agents/settings.lua"
cp examples/init.lua "$work/server.lua"
env -i PS1="demo> " HOME="$work" PATH="$work/bin" SHELL="$work/bin/bash" LANG=C.UTF-8 \
    XDG_RUNTIME_DIR="$work" XDG_CONFIG_HOME="$work" XDG_STATE_HOME="$work" \
    REX_SERVER="unix://$work/server.sock" "$(type -P python3)" -B demo/session.py "$work" "$@"
