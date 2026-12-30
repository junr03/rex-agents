#!/usr/bin/env bash
# Run in the Nix dev shell. Only the disposable demo uses this Rex binary.
set -euo pipefail
snapshot=https://pkgs.superlogical.com/rex/nix/snapshot/1.1.0-snapshot.3939.tar.gz
package=$(nix build --no-link --print-out-paths "$snapshot")
export PATH="$package/bin:$PATH"
case "${1:-tour}" in
    tour) exec bash demo/run.sh picker ;;
    check) exec bash demo/run.sh picker-check ;;
    serve) exec bash demo/run.sh picker-serve ;;
    record) exec bash demo/record.sh "${2:?Supply a new .mp4 path}" picker ;;
    *) echo 'Use tour, check, serve or record' >&2; exit 1 ;;
esac
