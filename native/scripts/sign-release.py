#!/usr/bin/env python3
"""Sign every nested Mach-O binary and audit its minimum macOS target."""
from pathlib import Path
import os, re, subprocess, json
app = Path(__file__).resolve().parents[1] / 'dist/L1001.app'
identity = os.environ['SIGNING_IDENTITY']
magic = {b'\xcf\xfa\xed\xfe', b'\xfe\xed\xfa\xcf', b'\xca\xfe\xba\xbe', b'\xbe\xba\xfe\xca', b'\xca\xfe\xba\xbf'}
records = []
for path in sorted(app.rglob('*')):
    if path.is_symlink() or not path.is_file(): continue
    with path.open('rb') as handle: is_macho = handle.read(4) in magic
    if not is_macho: continue
    info = subprocess.check_output(['xcrun', 'vtool', '-show-build', str(path)], text=True)
    targets = re.findall(r'(?:minos|version)\s+(\d+\.\d+(?:\.\d+)?)', info)
    # vtool LC_BUILD_VERSION uses minos; legacy binaries use LC_VERSION_MIN_MACOSX.
    targets = re.findall(r'minos\s+(\d+\.\d+(?:\.\d+)?)', info) or re.findall(r'version\s+(\d+\.\d+(?:\.\d+)?)', info)
    assert targets and all(tuple(map(int, t.split('.')[:2])) <= (15, 0) for t in targets), (str(path), targets)
    archs = subprocess.check_output(['lipo', '-archs', str(path)], text=True).strip()
    assert 'arm64' in archs, (str(path), archs)
    records.append(dict(path=str(path.relative_to(app)), minimum=targets, architectures=archs))
    subprocess.run(['codesign', '--force', '--options', 'runtime', '--timestamp', '--sign', identity, str(path)], check=True)
for framework in sorted(app.rglob('*.framework'), key=lambda p: len(p.parts), reverse=True):
    if not framework.is_symlink(): subprocess.run(['codesign', '--force', '--options', 'runtime', '--timestamp', '--sign', identity, str(framework)], check=True)
subprocess.run(['codesign', '--force', '--options', 'runtime', '--timestamp', '--sign', identity, str(app)], check=True)
subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
report = app.parents[1] / 'release/binary-audit.json'
report.write_text(json.dumps(records, indent=2) + '\n')
print(f'Verified and signed {len(records)} Mach-O binaries, all compatible with macOS 15.')
