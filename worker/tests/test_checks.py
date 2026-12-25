"""Voices fit the character; bad pictures and clips are caught before viewers see them."""
import unittest
from unittest import mock

from sos_worker import http, media, story
from sos_worker.pipeline import Pipeline
from test_motion import HAS_FFMPEG, ClipMotion, Db


class VoiceTest(unittest.TestCase):
    def test_gender_from_the_plan_decides_the_voice(self):
        V = media.CloudflareVoice
        self.assertIn(media.pick_voice({"name": "Lily", "gender": "woman"}, set(), V, 1), V.female)
        self.assertIn(media.pick_voice({"name": "Jack", "gender": "man"}, set(), V, 0), V.male)
        # a wrong voice from an earlier episode is replaced, a right one is kept
        self.assertIn(media.pick_voice({"gender": "woman", "voice_id": "orion"}, set(), V), V.female)
        self.assertEqual(media.pick_voice({"gender": "man", "voice_id": "orion"}, set(), V), "orion")

    def test_plan_keeps_genders(self):
        p = story.validate_plan({"genders": {"Lily": "Woman", "X": "?"}, "episodes": [{"number": 1}]})
        self.assertEqual(p["genders"], {"Lily": "woman"})


class MotionRuleTest(unittest.TestCase):
    def test_falling_objects_become_a_reaction(self):
        still = {"speaker": "Narrator", "line": "x", "shot": "wide", "visual": "rain"}
        hot = dict(still, visual="Emily", shot="medium", key=True, motion="The cup falls down")
        ep = story.validate_episode({"title": "t", "poll_options": ["a", "b"],
                                     "scenes": [still] * 8 + [hot]}, ["Emily"])
        self.assertNotIn("cup", ep["scenes"][-1]["visual"])
        self.assertIn("[key: Slow breath", ep["scenes"][-1]["visual"])


class Llm:
    name = "x"

    def __init__(self, answers):
        self.answers, self.asked = list(answers), 0

    def look(self, images, question):
        self.asked += 1
        return self.answers.pop(0) if self.answers else {"ok": True}


BAD = {"ok": False, "problem": "three hands"}


class PictureCheckTest(unittest.TestCase):
    def run_scene(self, answers, old=None):
        llm, images = Llm(answers), media.FakeImages()
        pipe = Pipeline(None, llm, 24, images=images)
        series = Db().series
        with mock.patch.object(images, "scene", return_value=(b"NEW", 0.01)) as draw:
            res = pipe._checked_scene("Medium: Emily waits", "Emily", "Hi", series, None, {}, old, 1)
        return res, draw.call_count

    def test_bad_picture_is_drawn_again(self):
        (img, usd, fine), n = self.run_scene([BAD])
        self.assertEqual((n, fine), (2, True))
        self.assertAlmostEqual(usd, 0.02)

    def test_gives_up_after_three(self):
        (_, _, fine), n = self.run_scene([BAD] * 3)
        self.assertEqual((n, fine), (3, False))

    def test_good_old_picture_is_kept_and_bad_one_replaced(self):
        self.assertEqual(self.run_scene([], old=b"OLD"), ((b"OLD", 0.0, True), 0))
        self.assertEqual(self.run_scene([BAD], old=b"OLD")[0][0], b"NEW")

    def test_no_answer_never_blocks(self):
        self.assertEqual(self.run_scene([None])[1], 1)


@unittest.skipUnless(HAS_FFMPEG, "ffmpeg not installed")
class ClipCheckTest(unittest.TestCase):
    def test_refused_clips_fall_back_to_the_still(self):
        db, motion, logs = Db(), ClipMotion(), []
        # scenes 1, 2: picture fine; both clips of scene 2 refused
        llm = Llm([{"ok": True}, {"ok": True}, BAD, BAD])
        pipe = Pipeline(db, llm, 24, video_height=640, motion=motion, motion_scenes=2, log=logs.append)
        pipe.run({"type": "assemble", "series_id": "s1", "episode_id": "e1"})
        self.assertEqual(len(motion.calls), 2)
        self.assertEqual(db.video, "s1/e1.mp4")
        self.assertTrue(any("still used" in m for m in logs))


if __name__ == "__main__":
    unittest.main()
