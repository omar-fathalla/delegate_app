import unittest

from app_check_report import parse_rows, split, table

TEXT = """2026-12-22T07:30:00.123Z,delegateCheckIn,INVALID
2026-12-22T08:30:00.123Z,delegateCheckIn,VALID
2026-12-22T22:30:00Z,staffPhoneLookup,MISSING
2026-12-22T22:30:00Z,staffPhoneLookup,
"""


class AppCheckReportTest(unittest.TestCase):
    def test_rows_are_in_cairo_time_and_unknown_status_is_skipped(self):
        rows = parse_rows(TEXT)
        self.assertEqual([f"{r[0]:%d %H}" for r in rows], ["22 09", "22 10", "23 00"])

    def test_split_and_share(self):
        groups = split(parse_rows(TEXT), lambda r: r[1])
        self.assertEqual(dict(groups["delegateCheckIn"]), {"INVALID": 1, "VALID": 1})
        out = table("callable", groups)
        self.assertRegex(out, r"delegateCheckIn +1 +1 +0 +50\.0%")
        self.assertRegex(out, r"staffPhoneLookup +0 +0 +1 +100\.0%")


if __name__ == "__main__":
    unittest.main()
