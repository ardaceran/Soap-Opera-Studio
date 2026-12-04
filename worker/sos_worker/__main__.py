"""Worker loop: claim a job, run it, mark it done or failed, repeat.

Run:  python -m sos_worker          (keeps running)
      python -m sos_worker --once   (handles queued jobs, then exits)
      python -m sos_worker --status (prints job counts; exit code 1 if any job failed)
"""

import os
import signal
import sys
import threading
import time
import traceback
from datetime import datetime, timedelta, timezone

from .config import Config
from .db import Db
from .llm import TransientLLMError, make_llm
from .media import MediaError, make_media, make_motion
from .pipeline import Pipeline


def log(msg: str) -> None:
    print(time.strftime("%H:%M:%S"), msg, flush=True)


HEARTBEAT_SECONDS = 60


class Heartbeat:
    """While a job runs, touch its row every minute so that other workers can tell
    a long job (a slow model, a long video) from one whose worker died."""

    def __init__(self, db, job_id: str, every: float = HEARTBEAT_SECONDS):
        self.db, self.job_id, self.every = db, job_id, every
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._beat, daemon=True)

    def _beat(self):
        while not self._stop.wait(self.every):
            try:
                self.db.touch_job(self.job_id)
            except Exception:
                pass  # a missed beat is fine; the next one tries again

    def __enter__(self):
        self._thread.start()
        return self

    def __exit__(self, *exc):
        self._stop.set()
        return False


def _stop_on_sigterm(signum, frame):
    # `docker compose` stops the worker with SIGTERM: treat it like Ctrl+C.
    raise KeyboardInterrupt


def requeue_stale(db, cfg) -> None:
    cutoff = datetime.now(timezone.utc) - timedelta(minutes=cfg.stale_job_minutes)
    n = db.requeue_stale(cutoff.isoformat().replace("+00:00", "Z"))
    if n:
        log(f"requeued {n} job(s) left running by a stopped worker")


def backfill_posters(db) -> int:
    """Episodes made before posters existed get one: a frame from their video.
    Free (FFmpeg only); errors are logged and never stop the worker."""
    import subprocess
    import tempfile
    from pathlib import Path
    from . import http
    made = 0
    for ep in db.episodes_with_video():
        poster = ep["video_path"].rsplit(".", 1)[0] + ".jpg"
        try:
            http.download(db.public_url("episodes", poster), timeout=30)
            continue                      # already has one
        except http.HttpError:
            pass
        try:
            with tempfile.TemporaryDirectory() as d:
                mp4 = Path(d) / "ep.mp4"
                mp4.write_bytes(http.download(db.public_url("episodes", ep["video_path"]),
                                              timeout=180))
                # 2.5 s skips the title card; that is the first scene.
                subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-ss", "4", "-i",
                                str(mp4), "-frames:v", "1", "-q:v", "3", "poster.jpg"],
                               cwd=d, check=True, capture_output=True)
                db.upload("episodes", poster, (Path(d) / "poster.jpg").read_bytes(),
                          "image/jpeg")
                made += 1
        except Exception as e:  # noqa: BLE001 - a poster is never worth stopping for
            log(f"poster for episode {ep['id']} skipped: {e}")
    return made


def status() -> None:
    counts = Db(Config.from_env()).job_counts()
    print("jobs:", ", ".join(f"{k} {v}" for k, v in sorted(counts.items())) or "none")
    sys.exit(1 if counts.get("failed") else 0)


def motion_check() -> None:
    """One short moving clip from the newest episode poster and one spoken line,
    to try the motion model without touching any episode. The clip is uploaded
    to episodes/motion-check/ and its link printed. Costs a few cents."""
    import tempfile
    from pathlib import Path
    from . import http, video
    cfg = Config.from_env()
    db = Db(cfg)
    _, voice = make_media(cfg)
    motion = make_motion(cfg, log)
    if not motion:
        log("motion check: no FAL_KEY or MOTION_SCENES=0, nothing to try")
        sys.exit(1)
    # A character portrait: one clear face, like the close-ups that become clips.
    people = [c for c in db.portraits() if c.get("ref_image_paths")]
    if not people:
        log("motion check: no character portrait yet (make one episode first)")
        sys.exit(1)
    who = people[0]
    image = http.download(db.signed_url("character-refs", who["ref_image_paths"][0]),
                          timeout=60)
    line = "You came back. After all these years, you finally came back."
    vid = who.get("voice_id")
    mp3, _ = voice.speak(line, vid if vid and voice.valid_voice(vid) else voice.narrator)
    with tempfile.TemporaryDirectory() as d:
        (Path(d) / "a.mp3").write_bytes(mp3)
        secs = video.duration(Path(d) / "a.mp3") + 0.3
    try:
        clip, usd = motion.animate(image, mp3, f"Close-up: {who['name']} speaks to "
                                   "someone off camera, emotional", who["name"], line, secs)
    except MediaError as e:
        log(f"motion check FAILED: {e}")
        sys.exit(1)
    path = f"motion-check/{int(time.time())}.mp4"
    db.upload("episodes", path, clip, "video/mp4")
    log(f"motion check OK · model {motion.model} · {secs:.1f} s · ${usd:.3f} · "
        f"{db.public_url('episodes', path)}")


def main() -> None:
    if "--status" in sys.argv:
        return status()
    if "--motion-check" in sys.argv:
        return motion_check()
    once = "--once" in sys.argv
    cfg = Config.from_env()
    db = Db(cfg)
    llm = make_llm(cfg)
    images, voice = make_media(cfg)
    motion = make_motion(cfg, log)
    pipe = Pipeline(db, llm, cfg.poll_hours, images, voice,
                    cfg.video_height, cfg.max_scenes,
                    (cfg.claude_usd_in, cfg.claude_usd_out), cfg.poll_minutes,
                    motion, cfg.motion_scenes, log)
    log(f"worker started · text model: {llm.name}"
        + (f" ({cfg.gemini_model})" if llm.name == "gemini" else "")
        + (f" ({cfg.claude_model})" if llm.name == "claude" else "")
        + f" · images: {images.name} · voice: {voice.name}"
        + (f" · motion: {cfg.motion_model}, {cfg.motion_scenes} key scenes" if motion
           else " · motion: off (stills only)")
        + f" · video {cfg.video_height}p"
        + (f" · first {cfg.max_scenes} scenes only" if cfg.max_scenes else "")
        + f" · votes last {cfg.poll_minutes or cfg.poll_hours * 60} min")

    try:
        n = backfill_posters(db)
        if n:
            log(f"made posters for {n} older episode(s)")
    except Exception as e:  # noqa: BLE001
        log(f"poster check skipped: {e}")

    signal.signal(signal.SIGTERM, _stop_on_sigterm)
    last_poll_check = 0.0
    # Scheduled runs (every few minutes on GitHub) stop once the queue has been
    # empty this long; the next scheduled run picks up anything new.
    idle_exit = float(os.environ.get("IDLE_EXIT_MINUTES") or 0) * 60
    idle_since = time.time()

    while True:
        # Close finished votes; each one queues the script of the next episode.
        if time.time() - last_poll_check >= cfg.poll_check_seconds:
            last_poll_check = time.time()
            try:
                requeue_stale(db, cfg)
                for sid, nxt, label in pipe.close_due_polls():
                    log(f"vote closed · series {sid[:8]} · winner: {label} · "
                        + (f"queued episode {nxt}" if nxt else "season finished"))
            except Exception as e:
                log(f"could not close votes: {e}")

        try:
            job = db.claim_next_job()
        except Exception as e:  # network or Supabase down: wait and retry
            log(f"could not reach Supabase: {e}")
            time.sleep(cfg.idle_seconds * 3)
            continue

        if not job:
            if once:
                log("queue empty, exiting")
                return
            if idle_exit and time.time() - idle_since >= idle_exit:
                log("queue empty, exiting until the next scheduled run")
                return
            time.sleep(cfg.idle_seconds)
            continue
        idle_since = time.time()

        label = f"{job['type']} · series {job['series_id'][:8]}"
        log(f"start  {label} (attempt {job.get('attempts')})")
        try:
            with Heartbeat(db, job["id"]):
                pipe.run(job)
            r = pipe.last
            db.finish_job(job["id"], r["provider"], r["cost"], r["episode_id"])
            log(f"done   {label} · {r['provider']} · ${r['cost']:.4f}")
            idle_since = time.time()
        except KeyboardInterrupt:
            # Stopping mid-job: hand the job straight back to the queue.
            try:
                db.release_job(job["id"], job.get("attempts"))
                log(f"stopped · {label} put back in the queue")
            except Exception as e:
                log(f"stopped · could not put {label} back ({e}); "
                    "it is requeued automatically after a few minutes")
            return
        except Exception as e:
            attempts = int(job.get("attempts") or 1)
            busy = isinstance(e, TransientLLMError)
            # A busy provider gets many more tries than a real error.
            limit = cfg.max_attempts * 5 if busy else cfg.max_attempts
            retry = attempts < limit and not isinstance(e, NotImplementedError)
            db.fail_job(job["id"], f"{type(e).__name__}: {e}", retry)
            log(f"{'retry' if retry else 'FAILED'} {label}: {e}")
            if not busy and not isinstance(e, NotImplementedError):
                traceback.print_exc()
            # Back off longer when the provider is busy.
            time.sleep(60 if busy else cfg.idle_seconds)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        log("stopped")
