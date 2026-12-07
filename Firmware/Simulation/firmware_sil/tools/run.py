#!/usr/bin/env python3
"""Workspace launcher that also works when the repository path contains spaces."""
from pathlib import Path
import os
import subprocess
import sys
HERE = Path(__file__).resolve().parents[1]
python = Path(os.environ.get('SIL_PYTHON', HERE/'.venv/bin/python'))
if not python.exists():
    sys.exit('SIL Python missing: create .venv and install requirements.txt, or set SIL_PYTHON.')
args = sys.argv[1:]
command = [str(python)]
if '--headless' not in args:
    mjpython = python.parent/'mjpython'
    if not mjpython.exists(): sys.exit(f'mjpython not found beside {python}')
    command.append(str(mjpython))  # Invoke its Python file, avoiding its shebang.
command.extend([str(HERE/'python/run_sil.py'), *args])
sys.exit(subprocess.call(command))
