#!/usr/bin/env bash
set -euo pipefail

# Check module discovery without starting a server or loading the user's config.
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
cp examples/init.lua "$fixture/init.lua"
mkdir "$fixture/agents"
cp agents/*.lua "$fixture/agents/"
cp examples/target.lua "$fixture/agents/target.lua"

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
