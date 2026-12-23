#!/usr/bin/env bash

set -Eeuo pipefail

readonly image="${YTDLP_IMAGE:-localhost/yt-dlp-deno:latest}"
readonly fedora_image="${FEDORA_IMAGE:-quay.io/fedora/fedora-minimal:latest}"
readonly deno_image="${DENO_IMAGE:-docker.io/denoland/deno:bin}"

if ! command -v podman >/dev/null 2>&1; then
    printf 'Error: podman is not installed or is not in PATH.\n' >&2
    exit 127
fi

# Only a colon in the last path component indicates a tag (registries can have ports).
case "${image##*/}" in
    *:latest) previous="${image%:*}:previous" ;;
    *:*)      previous="$image-previous" ;;
    *)        previous="$image:previous" ;;
esac

build_context="$(mktemp -d)"
trap 'rm -f -- "$build_context/iid" && rmdir -- "$build_context"' EXIT

# Keep the current tags untouched until the build and all checks succeed.
podman build \
    --pull=always \
    --no-cache \
    --layers=false \
    --iidfile "$build_context/iid" \
    --build-arg "FEDORA_IMAGE=$fedora_image" \
    --build-arg "DENO_IMAGE=$deno_image" \
    --file - \
    "$build_context" <<'CONTAINERFILE'
ARG FEDORA_IMAGE
ARG DENO_IMAGE

FROM ${DENO_IMAGE} AS deno
FROM ${FEDORA_IMAGE}

COPY --from=deno /deno /usr/local/bin/deno

RUN dnf --refresh --assumeyes --setopt=install_weak_deps=False upgrade \
    && dnf install --assumeyes --setopt=install_weak_deps=False \
        ca-certificates \
        ffmpeg-free \
        python3 \
    && python3 -m venv /opt/yt-dlp \
    && /opt/yt-dlp/bin/python -m pip install \
        --no-cache-dir \
        --upgrade \
        pip \
        "yt-dlp[default]" \
    && dnf clean all \
    && rm -rf /var/cache/dnf

ENV PATH="/opt/yt-dlp/bin:${PATH}" \
    HOME="/tmp/yt-dlp-home" \
    DENO_DIR="/tmp/deno"

# Prefer AV1, then resolution and frame rate. At equal quality, prefer a
# separate video track so yt-dlp can pick Opus instead of bundled audio.
RUN printf '%s\n' '--format-sort vcodec:av01,res,fps,+hasaud,acodec:opus' > /etc/yt-dlp.conf \
    && install --directory /downloads \
    && command -v ffmpeg \
    && command -v ffprobe \
    && command -v yt-dlp \
    && command -v deno \
    && python --version \
    && python -m pip check \
    && python -m pip show yt-dlp-ejs \
    && yt-dlp --version \
    && deno --version \
    && ffmpeg -version \
    && ffprobe -version

WORKDIR /downloads
ENTRYPOINT ["yt-dlp"]
CMD ["--help"]
CONTAINERFILE

new_id="$(<"$build_context/iid")"
new_id="${new_id#sha256:}"
if [[ ! $new_id =~ ^[0-9a-f]{64}$ ]]; then
    printf 'Error: Podman did not return a valid image ID.\n' >&2
    exit 1
fi

# Print an empty result only for a missing image. Propagate storage errors.
local_image_id() {
    local id status
    if podman image exists "$1"; then
        id="$(podman image inspect --format '{{.ID}}' "$1")" || return $?
        id="${id#sha256:}"
        if [[ ! $id =~ ^[0-9a-f]{64}$ ]]; then
            printf 'Invalid image ID for %s\n' "$1" >&2
            return 1
        fi
        printf '%s\n' "$id"
    else
        status=$?
        if (( status != 1 )); then
            return "$status"
        fi
    fi
}

old_id="$(local_image_id "$image")"
if [[ $old_id == "$new_id" ]]; then
    printf 'Image unchanged: %s\n' "$image"
    exit 0
fi

obsolete_id=
if [[ -n $old_id ]]; then
    obsolete_id="$(local_image_id "$previous")"
    podman tag "$old_id" "$previous"
    printf 'Previous image: %s\n' "$previous"
fi

podman tag "$new_id" "$image"
printf 'Built image: %s\n' "$image"

# Only the displaced backup is eligible. Never prune globally or force removal.
if [[ -n $obsolete_id && $obsolete_id != "$old_id" && $obsolete_id != "$new_id" ]]; then
    if ! dangling="$(podman images --quiet --no-trunc --filter "id=$obsolete_id" --filter dangling=true)"; then
        printf 'Warning: could not check obsolete image %s. Skipping cleanup.\n' "$obsolete_id" >&2
    elif [[ ${dangling#sha256:} == "$obsolete_id" ]]; then
        if podman image rm --no-prune "$obsolete_id" >/dev/null; then
            printf 'Removed obsolete image: %s\n' "$obsolete_id"
        else
            printf 'Warning: could not remove %s. It may still be in use.\n' "$obsolete_id" >&2
        fi
    fi
fi
