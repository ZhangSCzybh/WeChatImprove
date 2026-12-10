#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-friend-coordinator.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
python3 - "$project_dir" "$test_dir" <<'PY'
from pathlib import Path
import sys
root, temporary = map(Path, sys.argv[1:])
source = (root / "Controllers/CSFriendRelationshipCoordinator.m").read_text()
# Replace imports only. All lifecycle and persistence code remains production code.
(temporary / "CSFriendRelationshipCoordinator-under-test.inc").write_text(
    "\n".join(line for line in source.splitlines() if not line.startswith("#import"))
)
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
  -framework Foundation -I"$project_dir/Controllers" -I"$test_dir" \
  "$project_dir/Controllers/CSFriendRelationshipClassifier.m" \
  "$project_dir/Tests/FriendRelationshipCoordinatorTests.m" -o "$test_dir/tests"
"$test_dir/tests"
