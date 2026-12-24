"""Key scenes become moving video (fal.ai); every other scene stays a still."""

import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from sos_worker import http, media, story, video
from sos_worker.llm import FakeLLM
from sos_worker.pipeline import Pipeline, key_scenes

HAS_FFMPEG = bool(shutil.which("ffmpeg"))


def scene(i, line="Emily: Hello there.", visual="Medium: Emily in the hall"):
    return {"id": f"sc{i}", "idx": i, "dialogue": line, "visual_prompt": visual}


class KeyTagTest(unittest.TestCase):
    def test_split_key(self):
        self.assertEqual(media.split_key("Close-up: Emily gasps [key] [set: Hall]"),
                         ("Close-up: Emily gasps [set: Hall]", True))
        self.assertEqual(media.split_key("Wide: the hall"), ("Wide: the hall", False))
        # the set tag still parses after the key tag is removed
        self.assertEqual(media.split_set(media.split_key("Medium: x [key] [set: Hall]")[0]),
                         ("Medium: x", "Hall"))

    def test_prompt_asks_for_key_scenes_and_at_most_three_are_kept(self):
        self.assertIn('"key": true', story.episode_prompt(
            {"title": "t", "genre": "g", "setting": "s", "characters": []}, 1, [], None))
        raw = {"title": "t", "poll_options": ["a", "b"], "scenes": [
            {"speaker": "Narrator", "line": f"Line {i}", "shot": "medium", "visual": "Emily",
             "key": True, "motion": "Emily runs [out]"} for i in range(12)]}
        ep = story.validate_episode(raw, ["Emily"])
        marked = [i for i, s in enumerate(ep["scenes"]) if "[key" in s["visual"]]
        self.assertEqual(marked, [3, 7])       # three stills build up to each one
        self.assertIn("[key: Emily runs (out)]", ep["scenes"][3]["visual"])

    def test_talking_or_two_person_scenes_are_never_moving(self):
        def ep(speaker, visual):
            still = {"speaker": "Narrator", "line": "x", "shot": "wide", "visual": "rain"}
            hot = {"speaker": speaker, "line": "y", "shot": "medium", "visual": visual,
                   "key": True, "motion": "m"}
            raw = {"title": "t", "poll_options": ["a", "b"], "scenes": [still] * 8 + [hot]}
            return story.validate_episode(raw, ["Emily Hart", "Daniel Moss"])["scenes"][-1]["visual"]
        self.assertNotIn("[key", ep("Emily Hart", "Emily Hart"))
        self.assertNotIn("[key", ep("Narrator", "Emily Hart and Daniel Moss"))
        self.assertIn("[key: m]", ep("Narrator", "Emily Hart at the door"))

    def test_movement_is_separate_from_the_still(self):
        v = "Wide: Emily at the door [key: Emily runs out] [set: Hall]"
        self.assertEqual(media.split_key(v), ("Wide: Emily at the door [set: Hall]", True))
        self.assertEqual(media.key_motion(v), "Emily runs out")
        self.assertEqual(media.key_motion("Wide: x [key]"), "")

    def test_marked_scenes_win(self):
        sc = [scene(1), scene(2, visual="Close-up: Emily [key]"), scene(3)]
        self.assertEqual(key_scenes(sc, 3), {"sc2"})

    def test_fallback_is_one_narrator_beat_after_the_opening(self):
        beat = ("Narrator: Emily runs.", "Wide: Emily runs through the rain")
        sc = [scene(1, *beat), scene(2), scene(3), scene(4), scene(5, *beat), scene(6),
              scene(7, "Narrator: The house.", "Establishing: the house"), scene(8)]
        self.assertEqual(key_scenes(sc, 2), {"sc5"})
        self.assertEqual(key_scenes(sc[:4], 2), set())   # nothing fits: stills only
        self.assertEqual(key_scenes(sc, 0), set())


class FalMotionTest(unittest.TestCase):
    def test_submit_poll_download(self):
        calls = []

        def fake_request(method, url, headers, body=None, timeout=120):
            calls.append((method, url, body))
            if method == "POST":
                return {"status_url": "https://q/status", "response_url": "https://q/result"}
            if url.endswith("status"):
                return {"status": "IN_PROGRESS"} if len(calls) < 3 else {"status": "COMPLETED"}
            return {"video": {"url": "https://cdn/clip.mp4"}}

        m = media.FalMotion("k", "creatify/boreal", 0.01)
        with mock.patch.object(http, "request", side_effect=fake_request), \
                mock.patch.object(http, "download", return_value=b"MP4") as dl:
            clip, usd = m.animate(b"JPG", b"MP3", "Close-up: Emily gasps [set: Hall]",
                                  "Emily", "It was you!", 3.2, sleep=lambda s: None)
        self.assertEqual(clip, b"MP4")
        self.assertAlmostEqual(usd, 0.04)            # 4 s x $0.01
        body = calls[0][2]
        self.assertEqual(calls[0][1], "https://queue.fal.run/creatify/boreal")
        self.assertEqual(body["duration"], 4)
        self.assertEqual(body["aspect_ratio"], "9:16")
        self.assertTrue(body["image_url"].startswith("data:image/jpeg;base64,"))
        self.assertTrue(body["audio_url"].startswith("data:audio/mpeg;base64,"))
        self.assertIn('Emily: "It was you!"', body["prompt"])
        self.assertNotIn("[set:", body["prompt"])
        dl.assert_called_once()

    def test_failed_job_raises_media_error(self):
        def fake_request(method, url, headers, body=None, timeout=120):
            if method == "POST":
                return {"status_url": "s", "response_url": "r"}
            return {"status": "FAILED"}

        with mock.patch.object(http, "request", side_effect=fake_request):
            with self.assertRaises(media.MediaError):
                media.FalMotion("k").animate(b"J", b"A", "Wide: x", "Narrator", "Rain.", 2,
                                             sleep=lambda s: None)

    def test_unknown_model_falls_back_to_kling_avatar(self):
        calls = []

        def fake_request(method, url, headers, body=None, timeout=120):
            calls.append((method, url))
            if "creatify" in url:
                raise http.HttpError(404, '{"detail":"Application \\"boreal\\" not found"}')
            if method == "POST":
                return {"status_url": "https://q/status", "response_url": "https://q/result"}
            if url.endswith("status"):
                return {"status": "COMPLETED"}
            return {"video": {"url": "https://cdn/clip.mp4"}}

        logs = []
        m = media.FalMotion("k", "creatify/boreal", 0.01, log=logs.append)
        with mock.patch.object(http, "request", side_effect=fake_request), \
                mock.patch.object(http, "download", return_value=b"MP4"):
            clip, usd = m.animate(b"J", b"A", "Close-up: Emily", "Emily", "Hi.", 2.5,
                                  sleep=lambda s: None)
            # second scene: Boreal is not asked again
            m.animate(b"J", b"A", "Close-up: Emily", "Emily", "Hi.", 2.5, sleep=lambda s: None)
        self.assertEqual(clip, b"MP4")
        self.assertEqual(m.model, "fal-ai/kling-video/ai-avatar/v2/standard")
        self.assertAlmostEqual(usd, 3 * 0.0562)
        # queue then direct endpoint for Boreal, once only
        self.assertEqual(sum("creatify" in u for _, u in calls), 2)
        self.assertIn("https://fal.run/creatify/boreal", [u for _, u in calls])
        self.assertTrue(any("no model creatify/boreal" in x for x in logs))

    def test_dropped_connection_never_escapes(self):
        import urllib.error

        def fake_request(method, url, headers, body=None, timeout=120):
            raise urllib.error.URLError(ConnectionResetError(104, "Connection reset by peer"))

        m = media.FalMotion("k")
        with mock.patch.object(http, "request", side_effect=fake_request):
            with self.assertRaises(media.MediaError):   # the pipeline then uses the still
                m.animate(b"J", b"A", "Close-up: Emily", "Emily", "Hi.", 2, sleep=lambda s: None)

    def test_narrator_action_beat_uses_kling_image_to_video(self):
        calls = []

        def fake_request(method, url, headers, body=None, timeout=120):
            calls.append((method, url, body))
            if method == "POST":
                return {"status_url": "https://q/status", "response_url": "https://q/result"}
            if url.endswith("status"):
                return {"status": "COMPLETED"}
            return {"video": {"url": "https://cdn/clip.mp4"}}

        m = media.FalMotion("k")
        with mock.patch.object(http, "request", side_effect=fake_request), \
                mock.patch.object(http, "download", return_value=b"MP4"):
            clip, usd = m.animate(b"J", b"A", "Wide: Emily runs through the rain [set: Yard]",
                                  "Narrator", "Emily runs into the storm.", 3.1,
                                  sleep=lambda s: None)
        url, body = calls[0][1], calls[0][2]
        self.assertTrue(url.endswith("fal-ai/kling-video/v2.5-turbo/standard/image-to-video"))
        self.assertEqual(body["duration"], "5")
        self.assertIn("image_url", body)
        self.assertNotIn("audio_url", body)          # silent clip, our narrator voice on top
        self.assertIn("Emily runs through the rain", body["prompt"])
        self.assertAlmostEqual(usd, 0.21)           # Kling 2.5 Turbo: $0.21 per 5 s

    def test_image_prompt_keeps_two_people_apart(self):
        series = {"setting": "S", "characters": [
            {"name": "Emily", "description": "red hair"},
            {"name": "Daniel", "description": "grey suit"}]}
        p = media.scene_prompt("Medium: Emily argues with Daniel", "Emily", series, False)
        self.assertIn("no hugging", p)

    def test_kling_avatar_is_the_default(self):
        m = media.FalMotion("k")
        self.assertEqual(m.models[0], "fal-ai/kling-video/ai-avatar/v2/standard")

    def test_off_without_key_or_scenes(self):
        cfg = mock.Mock(fal_key="", motion_scenes=3)
        self.assertIsNone(media.make_motion(cfg))
        cfg = mock.Mock(fal_key="k", motion_scenes=0)
        self.assertIsNone(media.make_motion(cfg))


SERIES = {"id": "s1", "owner_id": "u1", "title": "T", "genre": "Drama", "setting": "S",
          "characters": [{"id": "c1", "name": "Emily", "role": "Heiress",
                          "description": "woman, red hair"}]}


class Db:
    def __init__(self):
        self.series = json.loads(json.dumps(SERIES))
        self.video = None
        self.episode = {"id": "e1", "series_id": "s1", "number": 1, "title": "Arrival",
                        "poll_options": ["a", "b"], "series": self.series, "scenes": [
                            scene(1), scene(2, visual="Close-up: Emily [key]"), scene(3)]}

    def get_episode_for_render(self, eid): return self.episode
    def update_character(self, cid, v): pass
    def update_scene(self, sid, v): pass
    def set_episode_video(self, eid, p): self.video = p
    def set_poll_closes(self, eid, t): pass
    def signed_url(self, b, p, seconds=3600): return f"https://signed/{p}"
    def upload(self, bucket, path, data, ctype):
        self.files = getattr(self, "files", {})
        self.files[f"{bucket}/{path}"] = data
        return path


class ClipMotion:
    """Makes a real 1-second test clip with FFmpeg (no network)."""
    def __init__(self, fail=False):
        self.fail, self.calls = fail, []

    def animate(self, image, audio, visual, speaker, line, secs):
        self.calls.append(visual)
        if self.fail:
            raise media.MediaError("quota")
        with tempfile.TemporaryDirectory() as d:
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i",
                            "testsrc=size=360x640:rate=24:duration=1", "-pix_fmt", "yuv420p",
                            "c.mp4"], cwd=d, check=True)
            return (Path(d) / "c.mp4").read_bytes(), 0.02


@unittest.skipUnless(HAS_FFMPEG, "ffmpeg not installed")
class AssembleMotionTest(unittest.TestCase):
    def test_key_scene_is_animated_and_episode_finishes(self):
        db, motion = Db(), ClipMotion()
        pipe = Pipeline(db, FakeLLM(), 24, video_height=640, motion=motion, motion_scenes=3)
        pipe.run({"type": "assemble", "series_id": "s1", "episode_id": "e1"})
        self.assertEqual(motion.calls, ["Close-up: Emily"])   # only the [key] scene
        self.assertEqual(db.video, "s1/e1.mp4")
        self.assertGreaterEqual(pipe.last["cost"], 0.02)
        self.assertIn("episodes/s1/e1.jpg", db.files)   # poster for the app

    def test_failed_clip_falls_back_to_the_still(self):
        db, motion = Db(), ClipMotion(fail=True)
        logs = []
        pipe = Pipeline(db, FakeLLM(), 24, video_height=640, motion=motion,
                        motion_scenes=3, log=logs.append)
        pipe.run({"type": "assemble", "series_id": "s1", "episode_id": "e1"})
        self.assertEqual(db.video, "s1/e1.mp4")
        self.assertTrue(any("still used" in m for m in logs))

    def test_clip_segment_matches_the_line_length(self):
        with tempfile.TemporaryDirectory() as d:
            work = Path(d)
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i",
                            "testsrc=size=360x640:rate=24:duration=1", "-pix_fmt", "yuv420p",
                            "clip.mp4"], cwd=d, check=True)
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i",
                            "sine=frequency=300:duration=2.5", "a.mp3"], cwd=d, check=True)
            name = video._clip_segment(work, "k1", "clip.mp4", "a.mp3", 2.8, 360, 640,
                                       [("Caption", "Hi")])
            self.assertAlmostEqual(video.duration(work / name), 2.8, delta=0.15)


class PosterBackfillTest(unittest.TestCase):
    @unittest.skipUnless(HAS_FFMPEG, "ffmpeg not installed")
    def test_old_episode_gets_a_frame_as_poster_new_one_is_skipped(self):
        from sos_worker.__main__ import backfill_posters
        with tempfile.TemporaryDirectory() as d:
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i",
                            "testsrc=size=180x320:rate=24:duration=6", "-pix_fmt", "yuv420p",
                            "v.mp4"], cwd=d, check=True)
            mp4 = (Path(d) / "v.mp4").read_bytes()

        class D:
            uploads = {}
            def episodes_with_video(self):
                return [{"id": "e1", "video_path": "s/e1.mp4"},
                        {"id": "e2", "video_path": "s/e2.mp4"}]
            def public_url(self, b, p): return p
            def upload(self, b, p, data, ct): self.uploads[p] = data

        def dl(url, timeout=120):
            if url == "s/e2.jpg":
                return b"JPG"                       # e2 already has a poster
            if url.endswith(".jpg"):
                raise http.HttpError(400, "not found")
            return mp4

        db = D()
        with mock.patch.object(http, "download", side_effect=dl):
            self.assertEqual(backfill_posters(db), 1)
        self.assertEqual(list(db.uploads), ["s/e1.jpg"])


if __name__ == "__main__":
    unittest.main()
