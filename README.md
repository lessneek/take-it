# Take It

Take It runs a Rust CLI, yt-dlp, FFmpeg and Deno in one local Podman image.
Downloads go into `./downloads` in the directory where you run the launcher.

## Build

Use rootless Podman on Linux with Meson and Ninja:

```sh
meson setup build
meson compile -C build image
```

If you have `uv`, you can replace `meson` in both commands with
`uv tool run --with ninja meson`. Rust and Cargo run in the builder stage.

The `image` target runs the Rust tests, builds the release binary, checks the
runtime tools and tags `localhost/take-it:latest`. Run `meson compile -C build image`
again to refresh the base images and yt-dlp. The build keeps one application
tag and records its image ID in `build/take-it.iid`.

## Run

Only Bash and Podman are needed after the build. Run as the user who built the
image. Replace `URL` with a quoted media URL.

```sh
./take-it.sh --help
./take-it.sh 'URL'
./take-it.sh --preview 'URL'
./take-it.sh --profile 1080p 'URL'
./take-it.sh --profile audio 'URL'
./take-it.sh -F 'URL'
./take-it.sh -o '%(title)s [%(id)s].%(ext)s' 'URL'
```

- `--preview` shows the title, duration, resolution, codecs and size (estimated
  when available) without downloading the media.
- `--profile audio` extracts audio. `720p`, `1080p` and `4k` limit the video
  height to 720, 1080 and 2160 pixels respectively.
- The default format order prefers AV1, then resolution and frame rate, with
  separate video and Opus audio preferred at equal quality.

Put Take It options first. From the first yt-dlp argument onward, the CLI
passes everything through unchanged. Use `--` to go straight to yt-dlp, for
example `./take-it.sh -- --help` or `./take-it.sh -- --version`.

The launcher creates `./downloads`, mounts it at `/downloads` with a private
SELinux label, and runs with your UID and GID. Paths passed to yt-dlp refer to
the container: for example, `./take-it.sh -a urls.txt` reads `./downloads/urls.txt`.
The container is removed when the command finishes.

## Image overrides

To change the application tag, export `YTDLP_IMAGE` before `meson setup` and
keep it set when launching. Use `meson setup --reconfigure build` to change it
in an existing build directory. `FEDORA_IMAGE` and `DENO_IMAGE` override the
base images at compile time.
