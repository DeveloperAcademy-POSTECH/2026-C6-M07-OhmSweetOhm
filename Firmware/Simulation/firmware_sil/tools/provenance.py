#!/usr/bin/env python3
"""Record commit and protected source hashes without copying firmware source."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

def record(firmware):
    firmware = firmware.resolve();repo = firmware.parents[1]
    def git(*args): return subprocess.check_output(['git', *args], cwd=repo)
    files = git('ls-files', '-z', '--', 'Firmware/IntegratedFirmware', 'Firmware/Simulation/Yangpaca').decode().split('\0')
    return {'commit': git('rev-parse', 'HEAD').decode().strip(),
            'branch': git('branch', '--show-current').decode().strip(),
            'firmware_root': str(firmware),
            'modified_protected_paths': git('diff', '--name-only', 'HEAD', '--', 'Firmware/IntegratedFirmware', 'Firmware/Simulation/Yangpaca').decode().splitlines(),
            'sha256': {name: hashlib.sha256((repo/name).read_bytes()).hexdigest() for name in files if name and (repo/name).is_file()}}
if __name__ == '__main__':
    p = argparse.ArgumentParser();p.add_argument('--firmware', required=True, type=Path);p.add_argument('--output', required=True, type=Path)
    args = p.parse_args();data = record(args.firmware)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(data, indent=2, ensure_ascii=False)+'\n')
    print(f"Provenance {data['commit'][:7]}: {len(data['sha256'])} protected files, modified={data['modified_protected_paths']}")
