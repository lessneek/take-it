project('take-it', meson_version: '>=0.58.0')

podman = find_program('podman')
image = run_command('printenv', 'YTDLP_IMAGE', check: false).stdout().strip()
if image == ''
    image = 'localhost/take-it:latest'
endif

# The image lives in Podman's store. Rebuild on request even if the ID file
# still exists, so a deleted image or a new yt-dlp release is picked up.
custom_target(
    'image',
    output: 'take-it.iid',
    command: [
        podman,
        'build',
        '--pull=always',
        '--layers=false',
        '--no-cache',
        '--build-arg',
        'FEDORA_IMAGE',
        '--build-arg',
        'DENO_IMAGE',
        '--tag',
        image,
        '--iidfile',
        '@OUTPUT@',
        meson.project_source_root(),
    ],
    build_by_default: true,
    build_always_stale: true,
    console: true,
)
