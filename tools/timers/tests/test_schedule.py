import unittest

from timers import ago, claude_prompt_index, fmt_cal, human_schedule


class Schedule(unittest.TestCase):
    def test_calendar(self):
        self.assertEqual(fmt_cal({"Hour": 8, "Minute": 5}), "daily 08:05")
        self.assertEqual(fmt_cal({"Weekday": 1, "Hour": 9}), "Mon 09:00")
        self.assertEqual(fmt_cal({"Minute": 30}), "hourly at :30")

    def test_interval_and_cron(self):
        self.assertEqual(human_schedule({"src": "launchd", "plist": {"StartInterval": 1200}}), "every 20 min")
        self.assertEqual(human_schedule({"src": "cron", "spec": "0 8 * * 1-5"}), "cron 0 8 * * 1-5")

    def test_claude_prompt_index(self):
        self.assertEqual(claude_prompt_index(["/x/claude", "-p", "hi", "--y"]), 2)
        self.assertEqual(claude_prompt_index(["/x/claude", "-p", "--y", "z", "--", "- hi"]), 5)
        self.assertIsNone(claude_prompt_index(["/bin/zsh", "-c", "echo"]))
        self.assertEqual(claude_prompt_index(["mise", "exec", "--", "/x/claude", "-p", "hi"]), 5)

    def test_ago(self):
        self.assertEqual(ago(30), "just now")
        self.assertEqual(ago(5 * 60 + 9), "5min ago")
        self.assertEqual(ago(3 * 86400), "3d ago")


if __name__ == "__main__":
    unittest.main()
