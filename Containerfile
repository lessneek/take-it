ARG FEDORA_IMAGE=quay.io/fedora/fedora-minimal:latest
ARG DENO_IMAGE=docker.io/denoland/deno:bin

FROM docker.io/library/rust:1-slim AS builder
WORKDIR /src
COPY Cargo.toml Cargo.lock ./
COPY src ./src
RUN cargo test --release --locked && cargo build --release --locked

FROM ${DENO_IMAGE} AS deno

FROM ${FEDORA_IMAGE}
ENV PATH="/opt/yt-dlp/bin:${PATH}" \
    HOME="/tmp/yt-dlp-home" \
    DENO_DIR="/tmp/deno"

RUN dnf --refresh -y --setopt=install_weak_deps=False upgrade \
    && dnf -y --setopt=install_weak_deps=False install \
        ca-certificates ffmpeg-free python3 \
    && dnf clean all \
    && python3 -m venv /opt/yt-dlp \
    && python -m pip install --no-cache-dir --upgrade pip "yt-dlp[default]" \
    && python -m pip check \
    && python -m pip show yt-dlp-ejs

COPY --from=deno /deno /usr/local/bin/deno
COPY --from=builder /src/target/release/take-it /usr/local/bin/take-it

# Prefer AV1, then resolution and frame rate. At equal quality prefer a
# separate video track so yt-dlp can select Opus over bundled audio.
RUN printf '%s\n' '--format-sort vcodec:av01,res,fps,+hasaud,acodec:opus' > /etc/yt-dlp.conf \
    && deno --version \
    && ffmpeg -version \
    && ffprobe -version \
    && take-it --version \
    && take-it -- --version

WORKDIR /downloads
ENTRYPOINT ["/usr/local/bin/take-it"]
