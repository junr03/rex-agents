#!/bin/sh
# Copy the module beside Rex's configuration. Registration stays explicit.
set -eu

case ${1-} in
    -h|--help) echo 'Usage: sh install.sh [path/to/init.lua]'; exit 0 ;;
    -*) echo 'Usage: sh install.sh [path/to/init.lua]' >&2; exit 2 ;;
esac
if [ "$#" -gt 1 ] || [ "${1-x}" = "" ]; then
    echo 'Usage: sh install.sh [path/to/init.lua]' >&2
    exit 2
fi

config=${1:-${REX_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/rex/init.lua}}
case $config in
    /*) ;;
    *) config=$PWD/$config ;;
esac
if [ -d "$config" ]; then
    echo "Expected a config file path, got a directory: $config" >&2
    exit 2
fi
dir=$(dirname "$config")
src=$(CDPATH='' cd "$(dirname "$0")" && pwd)
if [ ! -f "$src/agents/init.lua" ]; then
    echo 'Run the installer from an unpacked Rex Agents distribution.' >&2
    exit 1
fi

umask 077
mkdir -p "$dir"
if ! mkdir "$dir/agents"; then
    echo 'Cannot create agents/. For an existing install, see docs/install.md before upgrading.' >&2
    exit 1
fi
cp "$src"/agents/*.lua "$dir/agents/"
chmod u+w "$dir"/agents/*.lua

cat <<END
Installed $dir/agents
Check for conflicting Enter and shortcut bindings, then add to $config:

rex.plugin({ name = "com.junr03.agents", module = "agents" })
require("agents.bindings")
require("agents.return").setup({ shortcut = "cmd+shift+a" })

Agents monitors local and directly registered servers by default.
Review agents/settings.lua, run rex config check on your file, then rex config reload.
When rex block types lists com.junr03.agents, run rex block new com.junr03.agents.
END
