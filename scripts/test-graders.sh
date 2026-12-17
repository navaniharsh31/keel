#!/bin/sh
# Free check of the regex graders in evals/: each one must PASS on every fixture named
# evals/<case>/fixtures/<grader>.pass*.txt and FAIL on every <grader>.fail*.txt.
# Python's re stands in for the eval runner's JavaScript RegExp (same syntax for these patterns).
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$root" <<'PY'
import re
import sys
from pathlib import Path

import yaml

root = Path(sys.argv[1]) / "evals"
fixtures = set(root.glob("*/fixtures/*.txt"))
flag_values = {"i": re.I, "m": re.M, "s": re.S}
passed = failed = regex_count = paired = 0
missing = []

for path in sorted(root.glob("*/graders/*.md")):
    grader = yaml.safe_load(path.read_text(encoding="utf-8").split("---", 2)[1])
    if grader["type"] != "regex":
        continue

    regex_count += 1
    case = path.parent.parent
    name = f"{case.name}/{path.stem}"
    flags = 0
    for flag in grader.get("flags", ""):
        if flag not in flag_values:
            sys.exit(f"FAIL {name}: unsupported regex flag {flag!r}")
        flags |= flag_values[flag]
    pattern = re.compile(grader["pattern"], flags)
    match = grader.get("match", "contains")
    if match not in {"contains", "not_contains"} and not re.fullmatch(r"count:\d+", match):
        sys.exit(f"FAIL {name}: unsupported match mode {match!r}")
    absent = []
    for outcome in ("pass", "fail"):
        examples = sorted((case / "fixtures").glob(f"{path.stem}.{outcome}*.txt"))
        if not examples:
            absent.append(outcome)
        for fixture in examples:
            fixtures.remove(fixture)
            count = sum(1 for _ in pattern.finditer(fixture.read_text(encoding="utf-8")))
            if match.startswith("count:"):
                accepted = count == int(match.split(":")[1])
            else:
                accepted = (count > 0) == (match == "contains")
            label = f"{case.name}/{fixture.name}"
            if accepted == (outcome == "pass"):
                print(f"ok   {label}")
                passed += 1
            else:
                observed = "pass" if accepted else "fail"
                print(f"FAIL {label}: grader says {observed}")
                failed += 1
    if absent:
        missing.append(f"{name} (missing {' and '.join(absent)} fixture)")
    else:
        paired += 1

for fixture in sorted(fixtures):
    print(f"FAIL {fixture.relative_to(root)}: no matching regex grader")
    failed += 1
print(f"Regex fixture coverage: {paired}/{regex_count} graders have both pass and fail examples")
for item in missing:
    print(f"uncovered {item}")
print(f"{passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
PY
