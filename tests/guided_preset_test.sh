#!/usr/bin/env bash

set -o errexit
set -o nounset
set -o pipefail

root_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
python3 - "$root_dir" <<'PY'
import errno
import os
from pathlib import Path
import pty
import select
import subprocess
import sys
import tempfile
import time

root = Path(sys.argv[1])
with tempfile.TemporaryDirectory() as temporary:
    directory = Path(temporary)
    (directory / '.mknext').write_text('preset=configuredPreset\n')
    environment = dict(os.environ, PATH=f"{root}/tests/fakes:{os.environ['PATH']}",
                       MKNEXT_ENABLE_CLAUDE_GUARD='0')
    cases = [
        ('guided', ['--mode', 'guided'], True, 'chosenPreset'),
        ('explicit', ['--mode', 'guided', '--preset', 'explicitPreset'], False, 'explicitPreset'),
        ('yes', ['--mode', 'guided', '--yes'], False, 'configuredPreset'),
        ('default', [], False, 'configuredPreset'),
    ]
    for name, arguments, should_prompt, expected in cases:
        master, slave = pty.openpty()
        process = subprocess.Popen(
            [str(root / 'bin/mknext'), 'create', '--name', name, '--no-color', *arguments],
            cwd=directory, env=environment, stdin=slave, stdout=slave, stderr=slave,
        )
        os.close(slave)
        output = ''
        answered = set()
        deadline = time.monotonic() + 20
        try:
            while True:
                if time.monotonic() > deadline:
                    raise AssertionError(f'{name}: command timed out\n{output}')
                readable, _, _ = select.select([master], [], [], 0.1)
                if readable:
                    try:
                        chunk = os.read(master, 65536)
                    except OSError as error:
                        if error.errno != errno.EIO:
                            raise
                        break
                    if not chunk:
                        break
                    output += chunk.decode(errors='replace')
                for prompt, answer in [
                    ('shadcn preset code', 'chosenPreset\n'),
                    ('Vercel deployment region', '\n'),
                    ('Choose a backend', '\n'),
                    ('Add the current Tailscale', 'n\n'),
                    ('Make the first commit', 'n\n'),
                ]:
                    if prompt in output and prompt not in answered:
                        os.write(master, answer.encode())
                        answered.add(prompt)
                if process.poll() is not None and not readable:
                    break
            assert process.wait(timeout=5) == 0, output
            assert ('shadcn preset code' in output) == should_prompt, output
            assert f'preset={expected}\n' in (directory / name / '.mknext').read_text(), output
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
            os.close(master)
print('PASS: guided creation asks for presets and respects explicit defaults')
PY
