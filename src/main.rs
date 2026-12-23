use std::ffi::OsString;
use std::io::ErrorKind;
use std::os::unix::process::CommandExt;
use std::process::{Command, ExitCode};

use clap::{Parser, ValueEnum};

#[derive(Parser)]
#[command(
    version,
    about = "Download media with yt-dlp",
    arg_required_else_help = true,
    after_help = "Put Take It options first. Use `-- --help` for yt-dlp's full help."
)]
struct Cli {
    /// Extract audio or limit the video height
    #[arg(long, value_enum)]
    profile: Option<Profile>,

    /// Show the selected format and size without downloading
    #[arg(long)]
    preview: bool,

    /// URLs and yt-dlp options, passed through unchanged
    #[arg(required = true, trailing_var_arg = true, allow_hyphen_values = true)]
    args: Vec<OsString>,
}

#[derive(Clone, Copy, ValueEnum)]
enum Profile {
    Audio,
    #[value(name = "720p")]
    Hd,
    #[value(name = "1080p")]
    FullHd,
    #[value(name = "4k")]
    UltraHd,
}

impl Cli {
    fn yt_dlp(&self) -> Command {
        let mut cmd = Command::new("yt-dlp");
        if let Some(profile) = self.profile {
            let format = match profile {
                Profile::Audio => {
                    cmd.arg("--extract-audio");
                    "ba/b"
                }
                Profile::Hd => "bv*[height<=720]+ba/b[height<=720]",
                Profile::FullHd => "bv*[height<=1080]+ba/b[height<=1080]",
                Profile::UltraHd => "bv*[height<=2160]+ba/b[height<=2160]",
            };
            cmd.args(["--format", format]);
        }
        if self.preview {
            cmd.args([
                "--simulate",
                "--print",
                concat!(
                    "%(title)s | %(duration_string)s | %(resolution)s | %(vcodec)s / %(acodec)s | ",
                    "%(filesize,filesize_approx|unknown size)#.2D%(filesize,filesize_approx&B|)s"
                ),
            ]);
        }
        cmd.args(&self.args);
        cmd
    }
}

fn main() -> ExitCode {
    // Replace the entrypoint so yt-dlp receives signals and owns the exit status.
    let err = Cli::parse().yt_dlp().exec();
    eprintln!("take-it: cannot start yt-dlp: {err}");
    match err.kind() {
        ErrorKind::NotFound => ExitCode::from(127),
        _ => ExitCode::from(126),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn forwarded(args: &[&str]) -> Vec<OsString> {
        Cli::try_parse_from(["take-it"].iter().chain(args))
            .unwrap()
            .yt_dlp()
            .get_args()
            .map(OsString::from)
            .collect()
    }

    #[test]
    fn passes_yt_dlp_options_and_values_verbatim() {
        let args = [
            "-o",
            "%(title)s (HD).%(ext)s",
            "-F",
            "https://example.org/?a&b",
        ];
        assert_eq!(forwarded(&args), args);
        assert_eq!(forwarded(&["--", "--help"]), ["--help"]);
        assert_eq!(
            forwarded(&["--print", "--profile", "url"]),
            ["--print", "--profile", "url"]
        );
    }

    #[test]
    fn profiles_select_audio_or_cap_both_video_fallbacks() {
        assert_eq!(
            forwarded(&["--profile", "audio", "url"]),
            ["--extract-audio", "--format", "ba/b", "url"]
        );
        for (profile, height) in [("720p", 720), ("1080p", 1080), ("4k", 2160)] {
            let format = format!("bv*[height<={height}]+ba/b[height<={height}]");
            assert_eq!(
                forwarded(&["--profile", profile, "url"]),
                ["--format", &format, "url"]
            );
        }
    }

    #[test]
    fn preview_simulates_the_selected_profile() {
        let args = forwarded(&["--preview", "--profile", "audio", "url"]);
        assert_eq!(&args[..3], ["--extract-audio", "--format", "ba/b"]);
        assert_eq!(&args[3..5], ["--simulate", "--print"]);
        assert_eq!(args.last().unwrap(), "url");
    }
}
