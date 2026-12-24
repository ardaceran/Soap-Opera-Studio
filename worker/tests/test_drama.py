"""A one-sentence idea becomes a drama plan, and every episode is written from it."""
import unittest

from sos_worker import story

SERIES = {"title": "The Wedding Guest", "genre": "romantic drama", "setting": "a small town",
          "premise": "Emma comes home for her sister's wedding.",
          "characters": [{"name": "Emma"}, {"name": "Jack"}]}


class DramaTest(unittest.TestCase):
    def test_plan_asks_for_drama_and_keeps_it(self):
        self.assertIn("turn it into real drama", story.season_plan_prompt(SERIES))
        plan = story.validate_plan({
            "backstory": "They split up  without a word.", "wants": {"Emma": "to leave", "x": ""},
            "secrets": ["Jack wrote letters (episode 2)"], "episodes": [{"number": 1}]})
        self.assertEqual(plan["backstory"], "They split up without a word.")
        self.assertEqual(plan["wants"], {"Emma": "to leave"})
        p = story.episode_prompt(dict(SERIES, season_plan=plan), 1, [], None)
        self.assertIn("Jack wrote letters", p)
        self.assertIn("Emma: to leave", p)

    def test_older_or_broken_plans_still_work(self):
        plan = story.validate_plan({"wants": "?", "secrets": None, "episodes": [{"number": 1}]})
        self.assertEqual((plan["wants"], plan["secrets"], plan["backstory"]), ({}, [], ""))
        for old in ({}, plan):
            p = story.episode_prompt(dict(SERIES, season_plan=old), 1, [], None)
            self.assertNotIn("Under the surface", p)


if __name__ == "__main__":
    unittest.main()
