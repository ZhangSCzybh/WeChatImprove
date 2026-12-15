#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/wechat-backup-helper.XXXXXX")
trap 'rm -rf "$work"' EXIT
# Compile the production handlers against host UI doubles. Keep native dispatch,
# the actual codec, attachment import and snapshot storage in the round trip.
python3 - "$work" <<'PY'
from pathlib import Path
import sys
work = Path(sys.argv[1])
def section(source, start, end):
    begin = source.index(start)
    return source[begin:source.index(end, begin)]
settings = Path('Controllers/CSBackupSettingsViewController.m').read_text()
manager = Path('Controllers/CSBackupManager.m').read_text()
hook = Path('Hooks/RepeatHooks.xm').read_text()
menu = Path('Controllers/CSBackupFileHelperMenu.m').read_text()
(work/'BackupSendUI.h').write_text(section(settings, '- (NSString *)fileHelperFilename:', '- (void)showRecord:'))
(work/'BackupIO.h').write_text(section(manager, '- (void)importURL:', '- (void)remove:'))
(work/'BackupMenu.h').write_text(menu[menu.index('@interface CSBackupFileHelperMenu'):]+
    section(hook, 'static NSArray *CSAppendMessageMenuItem(', 'static NSArray *CSVideoParseMenuItems(')+
    section(hook, 'static NSArray *CSBackupRestoreMenuItems(', '%hook CommonMessageCellView'))
assert 'CSBackupRestoreMenuItems(self,' in section(hook, '%hook AppFileMessageCellView', '%end')
assert 'CSBackupRestoreMenuItems(self,' in section(hook, '%hook BaseMessageCellView', '%end')
PY
xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror -Wno-deprecated-declarations \
    -IControllers -I"$work" -framework Foundation -framework CoreFoundation -framework ImageIO -framework CoreGraphics \
    Controllers/CSMessageActionContext.m Controllers/CSMessageNativeActionAdapter.m Controllers/CSMessageSendAdapter.m \
    Controllers/CSScheduledTaskStore.m Controllers/CSAIReplyStore.m Controllers/CSAutomationStore.m \
    Controllers/CSGroupChatStore.m Controllers/CSGroupChatTemplate.m Controllers/CSBackupRegistry.m \
    Controllers/CSBackupCodec.m Controllers/CSBackupAssets.m Controllers/CSPluginStorage.m Controllers/CSBackupStore.m \
    Tests/BackupFileHelperTests.m -o "$work/tests"
TMPDIR="$work" "$work/tests" "$work"
