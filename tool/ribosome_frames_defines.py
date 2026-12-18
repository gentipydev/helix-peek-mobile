#!/usr/bin/env python3
"""The dart-defines `tool/ribosome_frames.dart` is built with, for one protein.

The app ships no protein data, so the frame-time tool is handed its record and
its catalog row at build time, from the tests' own fixtures:

    python3 tool/ribosome_frames_defines.py insulin > /tmp/ribosome_ins.json
    flutter run --release -d <device> -t tool/ribosome_frames.dart \
        --dart-define-from-file=/tmp/ribosome_ins.json
"""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FIXTURES = ROOT / "test" / "fixtures"


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    slug = sys.argv[1]
    rows = json.loads((FIXTURES / "catalog.json").read_text())["proteins"]
    row = next((r for r in rows if r["slug"] == slug), None)
    if row is None:
        print(f"no protein {slug!r} in the fixture catalog", file=sys.stderr)
        return 1
    record = FIXTURES / "mock" / f"gene_{row['gene'].lower()}.json"
    json.dump(
        {
            "TARGET": json.dumps(row, separators=(",", ":")),
            "RECORD": json.dumps(
                json.loads(record.read_text()), separators=(",", ":")
            ),
        },
        sys.stdout,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
