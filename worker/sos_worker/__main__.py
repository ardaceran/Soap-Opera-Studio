"""Worker loop: claim a job, run it, mark it done or failed, repeat.

Run:  python -m sos_worker          (keeps running)
      python -m sos_worker --once   (handles queued jobs, then exits)
      python -m sos_worker --status (prints job counts; exit code 1 if any job failed)
"""

import signal
import sys
import threading
import time
import traceback
from datetime import datetime, timedelta, timezone

from .config import Config
from .db import Db
from .llm import TransientLLMError, make_llm
from .media import make_media, make_motion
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


def status() -> None:
    counts = Db(Config.from_env()).job_counts()
    print("jobs:", ", ".join(f"{k} {v}" for k, v in sorted(counts.items())) or "none")
    sys.exit(1 if counts.get("failed") else 0)


def main() -> None:
    if "--status" in sys.argv:
        return status()
    once = "--once" in sys.argv
    cfg = Config.from_env()
    db = Db(cfg)
    llm = make_llm(cfg)
    images, voice = make_media(cfg)
    motion = make_motion(cfg)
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

    signal.signal(signal.SIGTERM, _stop_on_sigterm)
    last_poll_check = 0.0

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
            time.sleep(cfg.idle_seconds)
            continue

        label = f"{job['type']} · series {job['series_id'][:8]}"
        log(f"start  {label} (attempt {job.get('attempts')})")
        try:
            with Heartbeat(db, job["id"]):
                pipe.run(job)
            r = pipe.last
            db.finish_job(job["id"], r["provider"], r["cost"], r["episode_id"])
            log(f"done   {label} · {r['provider']} · ${r['cost']:.4f}")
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
