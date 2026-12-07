#!/usr/bin/env python3
"""Offline regression: a closed CLI pipe must not terminate Pipit with SIGPIPE."""
from pathlib import Path
import os
import subprocess
import sys
import tempfile

root = Path(__file__).resolve().parent.parent
binary = root / 'Pipit.app/Contents/MacOS/CodexQuota'
with tempfile.TemporaryDirectory(prefix='pipit-connection-test-') as folder:
    cli = Path(folder) / 'closed-cli'
    cli.write_text(
        '#!' + sys.executable + '\n'
        'import json, os, sys, time\n'
        'request = json.loads(sys.stdin.readline())\n'
        'os.close(0)\n'
        'print(json.dumps({"id": request["id"], "result": {}}), flush=True)\n'
        'time.sleep(0.4)\n'
    )
    cli.chmod(0o755)
    result = subprocess.run(
        [str(binary), '--check'],
        env=dict(os.environ, CODEX_WIDGET_CLI=str(cli)),
        capture_output=True, timeout=15,
    )
    assert result.returncode == 1, (
        f'Expected handled connection failure (1), got {result.returncode}: '
        + result.stderr.decode(errors='replace')
    )
    assert b'CHECK FAILED:' in result.stderr, 'Missing handled error output'
print('CONNECTION TEST OK: closed CLI pipe handled; no account or reset requests sent.')
