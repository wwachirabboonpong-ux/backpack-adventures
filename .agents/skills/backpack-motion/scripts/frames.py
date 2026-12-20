"""Extract unmodified frame order from local gameplay for motion inspection."""
import argparse
from pathlib import Path
import subprocess
import tempfile
import math

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--video", type=Path, default=Path("screenshots/gameplay ref.mp4"))
    parser.add_argument("--start", type=float, nargs="+", default=[5.5, 15.4])
    args = parser.parse_args()
    video = args.video.resolve(strict=True)
    if any(not math.isfinite(t) or t < 0 for t in args.start):
        parser.error("Start times must be finite and nonnegative")
    subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0",
                    "-show_entries", "stream=width,height,avg_frame_rate,r_frame_rate,duration",
                    str(video)], check=True)
    Path("build").mkdir(exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix="motion-review-", dir="build"))
    for i, t in enumerate(args.start):
        dest = out / f"{i+1}-{t:.3f}s.png"
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-ss", str(t), "-i",
                        str(video), "-map", "0:v:0", "-vf", "scale=144:-2,tile=8x3",
                        "-frames:v", "1", str(dest)], check=True)
        if not dest.is_file():
            raise SystemExit(f"No frames at {t}s")
        print(dest.resolve())

if __name__ == "__main__":
    main()
