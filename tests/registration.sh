#!/usr/bin/env bash
set -euo pipefail

# Check module discovery without starting a server or loading the user's config.
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
cp examples/init.lua "$fixture/init.lua"
REX_CONFIG="$fixture/init.lua" sh install.sh
cmp examples/init.lua "$fixture/init.lua"
test -w "$fixture/agents/settings.lua"

# A repeat install must leave private settings and the Rex config intact.
XDG_CONFIG_HOME="$fixture/custom root" REX_CONFIG="" sh install.sh
custom="$fixture/custom root/rex"
echo 'return { hosts = { include = { "local" } } }' > "$custom/agents/settings.lua"
if sh install.sh "$custom/init.lua"; then
    echo "Installer overwrote an existing module" >&2
    exit 1
fi
grep -q '"local"' "$custom/agents/settings.lua"
test ! -e "$custom/init.lua"

# Rex may exit successfully even when a missing module produces a warning.
rex config check "$fixture/init.lua" --json |
    jq -e '
        (.diagnostics | length) == 0 and
        (.plugins | length) == 1 and
        (.plugins[0] |
            .enabled and
            .name == "com.junr03.agents" and
            .module == "agents" and
            (.module_file | endswith("/agents/init.lua")))
    '
