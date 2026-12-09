#!/bin/bash
set -euo pipefail
project_dir="$(cd "$(dirname "$0")/.." && pwd)"
test_dir="$(mktemp -d "${TMPDIR:-/tmp}/wechat-scheduled-history.XXXXXX")"
trap 'rm -rf "$test_dir"' EXIT
python3 - "$project_dir" "$test_dir" <<'PY'
from pathlib import Path
import sys
root,out=map(Path,sys.argv[1:])
source=(root/'Controllers/CSScheduledTaskSettingsViewController.m').read_text()
def method(text,marker):
    start=text.index(marker); opening=text.index('{',start); depth=1; end=opening+1
    while depth:
        depth+=(text[end]=='{')-(text[end]=='}'); end+=1
    return text[start:end]
history=source.split('@interface CSScheduledTaskHistoryViewController',1)[1].split('@interface CSScheduledTaskSettingsViewController ()',1)[0]
(out/'ScheduledHistoryUnderTest.h').write_text('@interface CSScheduledTaskHistoryViewController'+history)
main=source.split('@implementation CSScheduledTaskSettingsViewController',1)[1]
(out/'ScheduledHistoryEntryUnderTest.h').write_text('\n'.join(method(main,marker) for marker in (
    '- (void)reload',
    '- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:',
    '- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:',
)))
(out/'ScheduledHistoryHelpersUnderTest.h').write_text('\n'.join(method(source,marker) for marker in (
    'static NSString *CSDateText(', 'static CSSettingItem *CSTaskRow(',
)))
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-unused-parameter \
  -framework Foundation -I"$test_dir" \
  "$project_dir/Tests/ScheduledTaskHistoryTests.m" -o "$test_dir/tests"
"$test_dir/tests"
