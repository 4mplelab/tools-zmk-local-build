#!/usr/bin/env python3
"""THIRD-PARTY-LICENSES.txt: the software in the firmware and its licences (make licenses).

Reads the SPDX documents that `west spdx` wrote for each build (the files that went into the firmware, with
the licence each file declares), and for every package that put files in:
  - its version and where it comes from,
  - the licences found in its files,
  - its licence text: the licence files at the top of the package, or, when it has none, the distinct
    copyright-and-licence comment blocks at the top of the files that were built (BSD-style licences ask for
    exactly that notice).

  licenses.py --root <config repo> --projects <west list output> --out THIRD-PARTY-LICENSES.txt <build dir>...
"""
import argparse
import hashlib
import re
from pathlib import Path

NOTICE_FILE = re.compile(r'^(licen[cs]e|copying|notice)', re.I)
# Packages that `west spdx` names differently from their folder.
APP_PACKAGE = 'app-sources'  # ZMK's app (zmk/app)


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def parse_spdx(path: Path):
    """{package name: {'files': [relative file names], 'licenses': {ids}}} for packages with files."""
    packages, current = {}, None
    for line in path.read_text(encoding='utf-8', errors='replace').splitlines():
        if line.startswith('PackageName: '):
            current = packages.setdefault(line.split(': ', 1)[1], {'files': [], 'licenses': set()})
        elif current is not None and line.startswith('PackageLicenseInfoFromFiles: '):
            current['licenses'].add(line.split(': ', 1)[1])
        elif current is not None and line.startswith('FileName: '):
            current['files'].append(line.split(': ', 1)[1].removeprefix('./'))
    return {k: v for k, v in packages.items() if v['files']}


def modules_of(build: Path):
    """Zephyr module name -> folder, from the build's zephyr_modules.txt ("name":"path":"cmake")."""
    found = {}
    text = (build / 'zephyr_modules.txt').read_text()
    for name, path in re.findall(r'^"([^"]+)":"([^"]+)"', text, re.M):
        found[name.replace('_', '-')] = Path(path)
    cache = (build / 'CMakeCache.txt').read_text()
    zephyr = re.search(r'^ZEPHYR_BASE:\w+=(.+)$', cache, re.M)
    if zephyr:
        found['zephyr'] = Path(zephyr.group(1))
    app = re.search(r'^APPLICATION_SOURCE_DIR:\w+=(.+)$', cache, re.M)
    if app:
        found['app'] = Path(app.group(1)).parent  # zmk/app -> zmk
    return found


def licence_of(text: str):
    """The licence a licence file is, from its first lines (for packages whose files carry no SPDX tag)."""
    head = text[:400]
    for pattern, spdx_id in ((r'MIT License|Permission is hereby granted, free of charge', 'MIT'),
                             (r'Apache License\s+Version 2\.0|Licensed under the Apache License, Version 2\.0', 'Apache-2.0'),
                             (r'BSD 3-Clause', 'BSD-3-Clause'),
                             (r"zlib|provided 'as-is',\s+without any express or\s+implied", 'Zlib')):
        if re.search(pattern, head, re.I):
            return spdx_id
    return None


def header_block(path: Path):
    """The first comment block of a source file when it carries a copyright, cleaned of comment marks."""
    try:
        text = path.read_text(encoding='utf-8', errors='replace')
    except OSError:
        return None
    m = re.match(r'\s*/\*(.*?)\*/', text, re.S)
    lines = m.group(1).splitlines() if m else [l for l in text.splitlines()[:40] if l.lstrip().startswith(('//', '#'))]
    cleaned = [re.sub(r'^\s*(\*|//|#)\s?', '', l).rstrip() for l in lines]
    block = '\n'.join(cleaned).strip()
    return block if re.search(r'copyright', block, re.I) else None


def git_info(projects_file: Path):
    """path -> (url, revision) from `west list -f "{abspath}|{url}|{revision}"`."""
    info = {}
    if projects_file and projects_file.exists():
        for line in projects_file.read_text().splitlines():
            parts = line.split('|')
            if len(parts) == 3:
                info[Path(parts[0]).resolve()] = (parts[1], parts[2])
    return info


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', type=Path, required=True)
    ap.add_argument('--projects', type=Path)
    ap.add_argument('--out', type=Path, required=True)
    ap.add_argument('--extra', action='append', default=[],
                    help='"title=path": a licence file to add, for what is linked in but not seen by west spdx (the C library)')
    ap.add_argument('builds', type=Path, nargs='+')
    args = ap.parse_args()

    packages, folders = {}, {}
    for build in args.builds:
        folders.update(modules_of(build))
        for doc in (build / 'spdx').glob('*.spdx'):
            if doc.name == 'build.spdx':
                continue  # generated build files, not sources
            for name, pkg in parse_spdx(doc).items():
                p = packages.setdefault(name, {'files': set(), 'licenses': set()})
                p['files'].update(pkg['files'])
                p['licenses'].update(pkg['licenses'])

    projects = git_info(args.projects)
    summary, texts = [], []
    for name in sorted(packages):
        pkg = packages[name]
        module = name.removesuffix('-sources').removesuffix('-deps')
        folder = folders.get(module) or folders.get(module.replace('-', '_'))
        if folder is None:
            continue
        top = folder.resolve()
        while top != top.parent and not (top / '.git').exists():
            top = top.parent  # the repository the module is in
        url, revision = projects.get(top, ('', ''))
        files = sorted(f for f in top.iterdir() if f.is_file() and NOTICE_FILE.match(f.name))
        ids = sorted(pkg['licenses'] - {'NOASSERTION', 'NONE'})
        if not ids:  # no SPDX tags in its files: tell the licence from its licence file
            ids = sorted({l for f in files if (l := licence_of(f.read_text(encoding='utf-8', errors='replace')))})
        title = module if module != 'app' else 'zmk'
        licence = ' / '.join(ids) if ids else '(see below)'
        if 'GPL-2.0-or-later' in ids and 'Apache-2.0' in ids:
            licence += '  (Apache-2.0 OR GPL-2.0-or-later: used under Apache-2.0)'
        version = revision[:12] if re.fullmatch(r'[0-9a-f]{40}', revision) else revision
        summary.append(f'- {title}  {version}  {licence}{"  " + url if url else ""}')

        if files:
            body = '\n\n'.join(f'[{f.name}]\n\n{f.read_text(encoding="utf-8", errors="replace").strip()}' for f in files)
        else:
            blocks = []
            for rel in sorted(pkg['files']):
                b = header_block(folder / rel)
                if b and b not in blocks:
                    blocks.append(b)
            body = '\n\n'.join(blocks) or f'Licence: {licence}'
        texts.append(f'{title}{"  " + url if url else ""}\n\n{body}')

    for extra in args.extra:
        title, path = extra.split('=', 1)
        texts.append(f'{title}\n\n{Path(path).read_text(encoding="utf-8", errors="replace").strip()}')
        summary.append(f'- {title}  (see below)')

    root = args.root
    rule = '\n\n' + '-' * 78 + '\n\n'
    head = '\n'.join([
        'このファームウェアに入っているソフトウェアと、そのライセンス',
        'Third-party software in this firmware, and their licences',
        '',
        'make licenses で作るファイルです（手で書き換えない）。build.yaml の全部のビルドを Zephyr の west spdx で調べ、',
        'ファームウェアに使われたファイルから一覧にしています。',
        'Made by `make licenses` (do not edit): every build in build.yaml, read with Zephyr\'s `west spdx`.',
        '',
        f'west.yml: {sha256(root / "config" / "west.yml")}',
        f'build.yaml: {sha256(root / "build.yaml")}',
        '',
        *summary,
    ])
    args.out.write_text(rule.join([head, *texts]) + '\n', encoding='utf-8')
    print(f'✅ {args.out}  ({len(summary)} packages)')


if __name__ == '__main__':
    main()
