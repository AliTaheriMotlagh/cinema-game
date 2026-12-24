import json
import pathlib
import unittest
from datetime import datetime

import make
import release
import words

SUMMARY = """443f66b A commit
PASS package (91 s)
✔ Test run with 88 tests in 25 suites passed after 15.095 seconds.
PASS mac (74 s)
play-mac on mac
Test Case '-[A testOne]' passed (29.6 seconds).
Test Case '-[A testTwo]' passed (9.6 seconds).
PASS play-mac (118 s)
play-small on iPhone 17e, iOS-26-5
Test Case '-[A testOne]' passed (29.6 seconds).
FAIL play-small (118 s)
"""
BUILD = {"number": 7, "version": "1.0 (7)", "tag": "build-7", "commit": "abc", "date": "2026-12-24T22:10:00+00:00", "file": "RollCredits-mac.zip",
         "megabytes": 171, "sha256": "00", "changes": ["Light & <shadow>"], "tests": {"play-mac": {"count": 3, "where": "macOS 26.1, Xcode 26.1"}}}


class Site(unittest.TestCase):
    def test_calendar_of_iran(self):
        for day, solar in {(2026, 12, 25): (1405, 10, 4), (2025, 3, 20): (1403, 12, 30), (2025, 3, 21): (1404, 1, 1), (2028, 3, 20): (1407, 1, 1), (2026, 9, 22): (1405, 6, 31)}.items():
            self.assertEqual(make.solar(datetime(*day)), solar)
        # Half past one in the morning in Tehran is still the day before in London.
        self.assertEqual(make.date("2026-12-24T22:10:00Z", "fa"), "۴ دی ۱۴۰۵")
        self.assertEqual(make.date("2026-12-24T22:10:00Z", "en"), "December 24, 2026")

    def test_only_what_passed_counts(self):
        found = release.tests(SUMMARY, {"system": "macOS 26.1, Xcode 26.1"})
        self.assertEqual(found["package"]["count"], 88)
        self.assertEqual(found["play-mac"], {"count": 2, "where": "macOS 26.1, Xcode 26.1"})
        self.assertNotIn("play-small", found)

    def test_pages(self):
        tested = json.loads((pathlib.Path(__file__).parent / "tested.json").read_text())
        for text in (words.FA, words.EN):
            empty = make.page(text, "o/r", "https://o.github.io/r", [], tested)
            self.assertNotIn("releases/download", empty)
            full = make.page(text, "o/r", "https://o.github.io/r", [BUILD], tested)
            self.assertIn("https://github.com/o/r/releases/download/build-7/RollCredits-mac.zip", full)
            self.assertIn("Light &amp; &lt;shadow&gt;", full)
            for page in (empty, full):
                self.assertNotRegex(page, r"\{\w*\}|\$\w")
        self.assertEqual(words.FA.keys(), words.EN.keys())
        self.assertEqual([len(s[3]) for s in words.FA["sheets"]], [len(s[3]) for s in words.EN["sheets"]])


if __name__ == "__main__":
    unittest.main()
