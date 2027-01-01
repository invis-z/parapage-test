#!/usr/bin/env python3
"""Place the hunks `git apply --reject` left behind, without guessing.

Each .rej hunk is looked up with every possible selection of its surrounding
lines. It is applied only if all selections that occur exactly once in the file
point to the same place. Anything else stays in the .rej file. Exits 1 if
something is left.

Usage: place_hunks.py <source directory>
"""
import re
import sys
from pathlib import Path


def find(lines, block):
    n = len(block)
    return [i for i in range(len(lines) - n + 1) if lines[i : i + n] == block]


def place(lines, hunk):
    """Return the file with the hunk applied, or None."""
    edits = [i for i, line in enumerate(hunk) if line[0] != " "]
    lead, trail = edits[0], len(hunk) - 1 - edits[-1]
    only_adds = all(line[0] != "-" for line in hunk)
    places = set()
    for a in range(lead + 1):
        for b in range(trail + 1):
            if only_adds and a + b == 0:
                continue
            part = hunk[lead - a : len(hunk) - trail + b]
            old = [line[1:] for line in part if line[0] in " -"]
            if not any(line.strip(" \t{}()[],;") for line in old):
                continue  # only brackets: says nothing about the place
            hits = find(lines, old)
            if len(hits) == 1:
                places.add(hits[0] + a)
    if len(places) != 1:
        return None
    at = places.pop()
    body = hunk[lead : len(hunk) - trail]
    old = [line[1:] for line in body if line[0] in " -"]
    new = [line[1:] for line in body if line[0] in " +"]
    return lines[:at] + new + lines[at + len(old) :]


def main():
    left = 0
    for rej in sorted(Path(sys.argv[1]).rglob("*.rej")):
        target = rej.with_suffix("")
        header, *hunks = re.split(r"^(?=@@ )", rej.read_text(), flags=re.M)
        kept = []
        lines = target.read_text().split("\n") if target.exists() else []
        for hunk in hunks:
            _, *body = hunk.rstrip("\n").split("\n")
            title = hunk.split("\n", 1)[0]
            result = place(lines, [line or " " for line in body]) if lines else None
            if result is None:
                kept.append(hunk)
            else:
                lines = result
                print(f"placed {target.name} {title}")
        if lines:
            target.write_text("\n".join(lines))
        if kept:
            left += len(kept)
            rej.write_text(header + "".join(kept))
            print(f"NOT placed: {len(kept)} hunk(s) in {target}")
        else:
            rej.unlink()
    sys.exit(1 if left else 0)


if __name__ == "__main__":
    main()
