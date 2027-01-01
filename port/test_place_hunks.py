#!/usr/bin/env python3
import unittest

from place_hunks import place


class PlaceTest(unittest.TestCase):
    def test_new_neighbour_line(self):
        # Overleaf 6.4 added "paywall" below the line we replace
        hunk = [" before", "-palette: [],", "+palette: [x],", " toolbar"]
        self.assertEqual(
            place(["before", "palette: [],", "paywall: [],", "toolbar"], hunk),
            ["before", "palette: [x],", "paywall: [],", "toolbar"],
        )

    def test_conflicting_places_are_refused(self):
        # Overleaf 6.4 added a second block between ours and "after". Lines
        # above say the first block, lines below say the second.
        hunk = [" if allowed {", "   a()", "+} else {", "+  b()", " }", " after"]
        lines = ["if allowed {", "  a()", "}", "if prefix {", "  c()", "}", "after"]
        self.assertIsNone(place(lines, hunk))

    def test_repeated_lines_are_refused(self):
        self.assertIsNone(place(["x", "y", "x", "y"], ["-x", "+z"]))


if __name__ == "__main__":
    unittest.main()
