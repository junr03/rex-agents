#!/usr/bin/env bash
# Run from the checkout in the record development shell.
set -euo pipefail
output=${1:?Supply a new .mp4 path}
if [[ -e "$output" || "$output" != *.mp4 ]]; then
    echo "Choose an unused .mp4 path" >&2
    exit 1
fi
work=$(mktemp -d /tmp/rex-video.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
# Never accept a caller's display or X credentials. Record only this xterm.
# Expand WINDOWID and DISPLAY only inside Xvfb.
# shellcheck disable=SC2016
env -i PATH="$PATH" HOME="$work" LANG=C.UTF-8 FONTCONFIG_FILE="$FONTCONFIG_FILE" \
    TOUR="${2:-tour}" xvfb-run -a -s '-screen 0 1920x1080x24 -nolisten tcp' \
    xterm -u8 -fa 'DejaVu Sans Mono' -fs 17 -geometry 82x26+0+0 \
    -bg '#101923' -fg '#e3edf4' -b 8 -xrm 'XTerm*color2: #68deab' \
    -xrm 'XTerm*color3: #ffcc70' -xrm 'XTerm*color4: #83baff' \
    -xrm 'XTerm*color6: #6be1ed' -xrm 'XTerm*boldColors: false' \
    -e bash -c '
        set -euo pipefail
        bash demo/run.sh "$TOUR" 2>"$HOME/log" | {
            IFS= read -r first
            printf "%s\n" "$first"
            ffmpeg -nostdin -loglevel error -f x11grab -draw_mouse 0 -framerate 24 \
                -window_id "$WINDOWID" -i "$DISPLAY" -an -c:v libx264 -preset fast \
                -vf "crop=trunc(iw/2)*2:trunc(ih/2)*2" -pix_fmt yuv420p -crf 15 \
                -movflags +faststart "$HOME/demo.mp4" 2>>"$HOME/log" &
            pid=$!
            cat
            kill -INT "$pid"
            wait "$pid" || [[ $? == 255 ]]
        }
        touch "$HOME/complete"
    '
if [[ ! -f "$work/complete" || ! -s "$work/demo.mp4" ]]; then
    cat "$work/log" >&2
    exit 1
fi
cp -n "$work/demo.mp4" "$output"
