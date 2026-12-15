import os
import plistlib
import re
import subprocess
import sys
from pathlib import Path

mode, directory, target = sys.argv[1:]
version = lambda value: tuple(int(x) for x in value.split('.'))
frameworks = sorted(Path(directory).glob('onnxruntime*.framework'))
if not any(p.name == 'onnxruntime.framework' for p in frameworks):
    raise SystemExit('ONNX Runtime framework missing')
for framework in frameworks:
    plist = framework / 'Info.plist'
    with plist.open('rb') as stream:
        info = plistlib.load(stream)
    binary = framework / info['CFBundleExecutable']
    architectures = subprocess.check_output(['lipo', '-archs', str(binary)], text=True).split()
    for arch in architectures:
        output = subprocess.check_output(['xcrun', 'vtool', '-arch', arch, '-show-build', str(binary)], text=True)
        found = re.findall(r'^\s*minos\s+(\d+(?:\.\d+)+)', output, re.MULTILINE)
        if not found or max(map(version, found)) > version(target):
            raise SystemExit(f'{framework.name} {arch} incompatible with iOS {target}: {found}')
        print(f'{framework.name} {arch}: Mach-O {found}, plist {info.get("MinimumOSVersion")}, app {target}')
    if mode == 'fix':
        info['MinimumOSVersion'] = target
        with plist.open('wb') as stream:
            plistlib.dump(info, stream)
        identity = os.environ.get('EXPANDED_CODE_SIGN_IDENTITY', '')
        if identity:
            subprocess.run(['codesign', '--force', '--sign', identity, '--preserve-metadata=identifier,entitlements,flags,runtime', str(framework)], check=True)
    elif mode == 'verify':
        if info.get('MinimumOSVersion') != target:
            raise SystemExit(f'Unexpected minimum OS in {framework}')
        subprocess.run(['codesign', '--verify', '--strict', str(framework)], check=True)
    else:
        raise SystemExit('Unknown mode')
