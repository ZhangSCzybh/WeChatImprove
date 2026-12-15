#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/wechat-reference.XXXXXX")"
trap 'rm -rf "$work"' EXIT
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -IControllers \
  -framework Foundation -framework CoreGraphics -framework ImageIO \
  Controllers/CSCalendarImageCropSource.m Controllers/CSCalendarImageStore.m \
  Controllers/CSQuickPanelBackgroundImageStore.m Controllers/CSManagedImageFile.m \
  Controllers/CSCalendarProfile.m Controllers/CSBackupMutation.m Tests/ImageReferenceTests.m -o "$work/test"
"$work/test" "$work"
