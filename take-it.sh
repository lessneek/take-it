#!/usr/bin/env bash
set -euo pipefail

mkdir -p -- "$PWD/downloads"
options=(--rm --pull=never --userns=keep-id --interactive)
[[ -t 0 && -t 1 ]] && options+=(--tty)

exec podman run "${options[@]}" \
    --volume "$PWD/downloads:/downloads:rw,Z" \
    "${YTDLP_IMAGE:-localhost/take-it:latest}" "$@"
