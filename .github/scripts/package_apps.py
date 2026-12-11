"""Build verified app and collection ZIPs from tracked distribution files only."""
import argparse
import hashlib
import re
import subprocess
from pathlib import Path, PurePosixPath
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

ROOT = Path(__file__).resolve().parents[2]


def write_zip(path, payload):
    with ZipFile(path, 'w', compression=ZIP_DEFLATED, compresslevel=9) as archive:
        for name, data in sorted(payload.items()):
            info = ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = ZIP_DEFLATED
            info.external_attr = 0o100644 << 16
            archive.writestr(info, data)
    with ZipFile(path) as archive:
        if archive.testzip() is not None or set(archive.namelist()) != set(payload):
            raise ValueError(f'Archive verification failed: {path.name}')
        for name, data in payload.items():
            if archive.read(name) != data:
                raise ValueError(f'Archive content mismatch: {name}')
    print(f'Verified {path.name}: {len(payload)} files')


def package(tag):
    if tag and not re.fullmatch(r'v(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){1,3}', tag):
        raise ValueError('Expected a numeric collection tag such as v1.0.1.')
    tracked = subprocess.check_output(['git', 'ls-files', '-z'], cwd=ROOT).decode('utf-8').split('\0')
    apps = sorted({n.split('/')[0] for n in tracked if n.startswith('crispy_') and n.endswith('/manifest.ini') and n.count('/') == 1})
    if not apps:
        raise ValueError('No tracked app manifests found.')
    output = ROOT / 'release-artifacts'
    output.mkdir(exist_ok=True)
    bundle = {}
    archives = []
    versions = []
    for app in apps:
        payload = {}
        for name in tracked:
            if not name.startswith(app + '/'):
                continue
            parts = PurePosixPath(name).parts
            if any(p.startswith('.') or p.lower() in ('backups', '__pycache__', 'node_modules') for p in parts):
                continue
            if name.lower().endswith(('.backup', '.preblacklist', '.bak', '.tmp', '.log', '.pyc', '~')):
                continue
            path = ROOT / name
            if path.is_symlink() or not path.resolve().is_relative_to(ROOT.resolve()):
                raise ValueError(f'Refusing linked package file: {name}')
            payload[name] = path.read_bytes()
        for required in (f'{app}/manifest.ini', f'{app}/{app}.lua'):
            if required not in payload:
                raise ValueError(f'Missing app input: {required}')
        manifest = payload[f'{app}/manifest.ini'].decode('utf-8-sig')
        about = re.search(r'(?ms)^\[ABOUT\]\s*\n(.*?)(?=^\[|\Z)', manifest)
        version = re.search(r'(?m)^VERSION\s*=\s*(\S+)\s*$', about.group(1) if about else '')
        if not version:
            raise ValueError(f'Missing ABOUT version: {app}')
        versions.append((app, version.group(1)))
        archive = output / f'{app}.zip'
        write_zip(archive, payload)
        archives.append(archive)
        bundle.update(payload)
    for name in ('README.md', 'LICENSE', 'LICENSE.md', 'LICENSE.txt', 'NOTICE'):
        if name in tracked:
            bundle[name] = (ROOT / name).read_bytes()
    archive = output / 'crispy_apps_bundle_all_in_one.zip'
    write_zip(archive, bundle)
    archives.append(archive)
    sums = ''.join(f'{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n' for p in sorted(archives))
    (output / 'SHA256SUMS.txt').write_text(sums, encoding='ascii')
    notes = [f'# Crispy Assetto Corsa Apps {tag or "manual build"}', '',
             'Download an individual app ZIP or the all-in-one bundle. Extract the app folders into `assettocorsa/apps/lua/`.', '',
             'App versions are independent of the collection release tag.', '', '| App | Version |', '| --- | --- |']
    notes.extend(f'| {app} | {version} |' for app, version in versions)
    for app, version in versions:
        if 'test' in version.lower():
            notes.extend(['', f'`{app}` identifies itself as a test build; see its included documentation for limitations.'])
    notes.append('')
    (output / 'release-notes.md').write_text('\n'.join(notes), encoding='utf-8')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--tag', default='')
    package(parser.parse_args().tag)
