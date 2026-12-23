#!/usr/bin/env bash

set -Eeuo pipefail

readonly image="${YTDLP_IMAGE:-localhost/yt-dlp-deno:latest}"

if (( $# == 0 )); then
    printf 'Usage: %s [yt-dlp options] URL [URL ...]\n' "${0##*/}" >&2
    exit 2
fi

if ! command -v podman >/dev/null 2>&1; then
    printf 'Error: podman is not installed or is not in PATH.\n' >&2
    exit 127
fi

if ! podman image exists "$image"; then
    printf 'Error: image %s does not exist. Run build-yt-dlp-image.sh first.\n' \
        "$image" >&2
    exit 1
fi

podman_options=(
    --rm
    --userns=keep-id
    --user "$(id -u):$(id -g)"
    --volume "$PWD/downloads:/downloads:rw,Z"
    --workdir /downloads
    --env HOME=/tmp/yt-dlp-home
    --env DENO_DIR=/tmp/deno
)

if [[ -t 0 ]]; then
    podman_options+=(--interactive)
fi

if [[ -t 0 && -t 1 ]]; then
    podman_options+=(--tty)
fi

exec podman run "${podman_options[@]}" "$image" "$@"
