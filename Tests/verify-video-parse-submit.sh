#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-video-parse-submit.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT

python3 - "$project_dir" "$test_dir" <<'PY'
from pathlib import Path
import re
import sys

project, output = map(Path, sys.argv[1:])
source = (project / "Controllers/CSVideoParseCoordinator.m").read_text()
for name in ("isCurrent", "submit", "remove"):
    match = re.search(r"^- \([^\n)]+\)" + name + r"(?=[ :{])", source, re.M)
    if not match:
        raise SystemExit(f"Missing production method: {name}")
    opening = source.index("{", match.start())
    end, depth = opening + 1, 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    (output / f"{name}UnderTest.h").write_text(source[match.start():end] + "\n")
PY

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    -I"$test_dir" "$project_dir/Tests/VideoParseSubmitTests.m" -o "$test_dir/tests"
"$test_dir/tests"
