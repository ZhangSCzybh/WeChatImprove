#!/usr/bin/env python3
"""Use the production group role lookup and confirm persisted list keys."""
import json
from pathlib import Path
import sys

root = Path(__file__).resolve().parent.parent
source = (root / 'Controllers/CSGroupListAdapter.m').read_text()
start = source.index('BOOL CSGroupCardPosition(')
brace = source.index('{', start)
depth = 1
end = brace + 1
while depth:
    if source[end] == '{':
        depth += 1
    elif source[end] == '}':
        depth -= 1
    end += 1

baseline = json.loads((root / 'Tests/ListCornerBaseline.json').read_text())
keys = ','.join(f'@[@"{name}",{name}]' for name in baseline['keys'])
output = source[start:end] + f'\nstatic NSArray *ProductionKeys(void) {{ return @[{keys}]; }}\n'
Path(sys.argv[1]).write_text(output)
