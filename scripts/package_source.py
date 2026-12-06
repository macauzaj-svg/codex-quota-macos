#!/usr/bin/env python3
"""Create the allowlisted, source-only GitHub archive (no credentials or builds)."""
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED
import os
import time

root = Path(__file__).resolve().parent.parent
output = root.parent / 'CodexQuota.zip'
root_names = ['README.md', 'README.en.md', 'LICENSE', 'NOTICE.md', 'Astryx-LICENSE.txt',
              'CHANGELOG.md', 'CONTRIBUTING.md', 'SECURITY.md', 'VERSION', 'build.command',
              '.gitignore', '.gitattributes', '.editorconfig']
paths = [root / name for name in root_names]
for folder in ['Source', 'Resources', 'docs', 'scripts', '.github']:
    paths.extend((root / folder).rglob('*'))
files = []
for path in sorted(set(paths)):
    relative = path.relative_to(root)
    if not path.is_file() or path.is_symlink():
        continue
    if any(part in {'.git', '__pycache__', '.DS_Store'} for part in relative.parts):
        continue
    if path.suffix in {'.pyc', '.zip', '.sha256'} or path.name in {'auth.json', '.env'}:
        continue
    files.append(path)
with ZipFile(output, 'w', compression=ZIP_DEFLATED) as archive:
    for path in files:
        relative = path.relative_to(root)
        item = ZipInfo('CodexQuota/' + relative.as_posix(), time.localtime(path.stat().st_mtime)[:6])
        item.create_system = 3
        executable = path.suffix == '.command' or (relative.parts[0] == 'scripts' and path.suffix == '.py')
        item.external_attr = (0o100755 if executable else 0o100644) << 16
        archive.writestr(item, path.read_bytes(), compress_type=ZIP_DEFLATED)
print('Source archive: %s (%s files)' % (output, len(files)))
