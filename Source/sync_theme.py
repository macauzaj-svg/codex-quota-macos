#!/usr/bin/env python3
"""Extract Astryx Neutral colors with a blue accent, preserving the approved layout."""
import os
import re
import subprocess
from pathlib import Path

root = Path(os.environ.get('ASTRYX_REFERENCE', str(Path.home() / 'Documents/Codex/references/astryx')))
source = root / 'packages/native/apple/Sources/Astryx/Theme/Generated/NeutralTheme.swift'
destination = Path(__file__).parent / 'AstryxTheme.swift'
if not source.exists():
    if destination.exists():
        print('Astryx reference unavailable; using the bundled Neutral token snapshot.')
        raise SystemExit(0)
    raise SystemExit('Missing Astryx reference and bundled theme snapshot.')

text = source.read_text()
parts = text.split('dark: Tokens(', 1)
if len(parts) != 2:
    raise SystemExit('Astryx theme format changed: inspect the reference before updating.')
keys = ['accent', 'accentMuted', 'backgroundBody', 'backgroundCard', 'border', 'textPrimary',
        'textSecondary', 'textDisabled', 'onAccent', 'neutral', 'track', 'textWarning', 'overlayHover', 'overlayPressed']
colors = []
for part in parts:
    values = {}
    for key in keys:
        match = re.search(r'^\s+' + key + r': (Color\(.+\)),?$', part, re.M)
        if not match:
            raise SystemExit('Missing Astryx color token: ' + key)
        values[key] = match.group(1)
    blue = re.search(r'^\s+info: (Color\(.+\)),?$', part, re.M)
    if not blue:
        raise SystemExit('Missing Astryx blue accent token: info')
    values['accent'] = blue.group(1)
    values['accentMuted'] = blue.group(1) + '.opacity(0.12)'
    colors.append(values)

# Keep the user-approved geometry when switching color themes.
numbers = {'s1': '6', 's2': '12', 's3': '18', 's4': '24',
           'container': '18', 'element': '12', 'elementSm': '36'}
commit = subprocess.check_output(['git', '-C', str(root), 'rev-parse', '--short=8', 'HEAD'], text=True).strip()
lines = ['// Copyright (c) Meta Platforms, Inc. and affiliates.',
         '// Neutral colors with the blue info token as accent, from Astryx (MIT).',
         '// Reference commit: ' + commit + '. Regenerate with Source/sync_theme.py.',
         'import SwiftUI', '', 'struct QuotaColors {']
lines += ['    let ' + key + ': Color' for key in keys]
lines += ['}', '', 'enum QuotaTheme {']
lines += ['    static let ' + key + ': CGFloat = ' + value for key, value in numbers.items()]
lines += ['    static func colors(_ scheme: ColorScheme) -> QuotaColors {', '        if scheme == .dark {', '            return QuotaColors(']
for index, palette in enumerate([colors[1], colors[0]]):
    if index == 1:
        lines += ['        } else {', '            return QuotaColors(']
    lines += ['                ' + key + ': ' + palette[key] + (',' if i < len(keys) - 1 else '') for i, key in enumerate(keys)]
    lines += ['            )']
lines += ['        }', '    }', '}', '']
destination.write_text('\n'.join(lines))
license_text = (root / 'LICENSE').read_text()
(destination.parent.parent / 'Astryx-LICENSE.txt').write_text(license_text)
print('Synced Astryx Neutral colors with blue accent from ' + commit)
