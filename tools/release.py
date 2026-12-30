"""Package and publish only the reviewed, tested main commit."""
from pathlib import Path
from versions import build, version, tag
import hashlib
import json
import os
import plistlib
import shutil
import subprocess
import zipfile

repo = 'Tiontec/lucida-album'
dist = Path('dist')


def check(ok, message):
    if not ok:
        raise SystemExit(message)


def command(*args):
    return subprocess.check_output(args, text=True).strip()


def api(path):
    return json.loads(command('gh', 'api', f'repos/{repo}/{path}'))


def verify_ipa(path):
    with zipfile.ZipFile(path) as archive:
        check(archive.testzip() is None, "IPA CRC")
        base = "Payload/LucidaAlbum.app/"
        info = plistlib.loads(archive.read(base + 'Info.plist'))
        for key, value in {
            'CFBundleIdentifier': 'com.lucida.album.ios',
            'CFBundleDisplayName': '澄影相册',
            'CFBundleShortVersionString': version,
            'CFBundleVersion': build,
            'CFBundleExecutable': 'LucidaAlbum',
        }.items():
            check(info.get(key) == value, key)
        check(archive.getinfo(base+'LucidaAlbum').file_size > 0, "Empty executable")
        check(base+'Assets.car' in archive.namelist(), 'Asset catalog')
        check('NSCameraUsageDescription' not in info and 'NSMicrophoneUsageDescription' not in info, 'Camera permission')
        check(info.get('NSPhotoLibraryUsageDescription') and info.get('NSPhotoLibraryAddUsageDescription'), 'Photos permission')


def sources(sha):
    result = []
    for folder, name, required in (
        ('', f'LucidaAlbum-{tag}-source.zip',
         ['.github/workflows/build.yml', '.github/workflows/release.yml', 'ios/project.yml', 'android/gradlew', 'artwork/LucidaAlbum.png']),
        ('ios', f'LucidaAlbum-ios-{version}.zip', ['project.yml', 'Rebuild/Sources/AlbumEditor.swift']),
        ('android', f'LucidaAlbum-Android-{tag}-source.zip', ['gradlew', 'gradle/wrapper/gradle-wrapper.jar', 'app/src/main/AndroidManifest.xml']),
    ):
        path = dist / name
        tree = f'{sha}:{folder}' if folder else sha
        command('git', 'archive', '--format=zip', '-o', str(path), tree)
        if folder:
            with zipfile.ZipFile(path, 'a') as archive:
                archive.comment = sha.encode()
        with zipfile.ZipFile(path) as archive:
            check(archive.testzip() is None and archive.comment == sha.encode(), name)
            check(set(required).issubset(archive.namelist()), "Incomplete "+name)
            check(not any(f.lower().endswith(('.jks', '.keystore', '.p12', '.key', '.pass', 'release-signature.json', 'local.properties')) for f in archive.namelist()), 'Private file in source')
        result.append(path)
    return result


def assets(sha):
    verify_ipa(dist / 'LucidaAlbum-unsigned.ipa')
    paths = sources(sha)
    for path, name in [
        (dist / 'LucidaAlbum-unsigned.ipa', f'LucidaAlbum-ios-{version}-unsigned.ipa'),
        (dist / 'signed.apk', f'LucidaAlbum-Android-{tag}-release.apk'),
        (Path('CHANGES.md'), f'LucidaAlbum-{tag}-CHANGES.md'),
        (Path('artwork/LucidaAlbum.png'), 'LucidaAlbum-Icon.png'),
    ]:
        target = dist / name
        shutil.copyfile(path, target)
        paths.append(target)
    sums = dist / 'SHA256SUMS.txt'
    sums.write_text(''.join(f'{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n' for p in paths))
    paths.append(sums)
    return {p.name: 'sha256:'+hashlib.sha256(p.read_bytes()).hexdigest() for p in paths}


def publish():
    sha = os.environ['SOURCE_SHA']
    run = os.environ['BUILD_RUN']
    check(os.environ['GITHUB_REPOSITORY'] == repo and run.isdecimal(), 'Release context')
    check(command('git', 'rev-parse', 'HEAD') == sha == api('commits/main')['sha'], 'Source moved')
    digests = assets(sha)
    title = f'澄影相册 {version} · iOS 与 Android'
    existing = [item for item in api('releases?per_page=100') if item['tag_name'] == tag]
    if not existing:
        command('gh', 'release', 'create', tag, '--draft', '--target', sha, '--title', title, '--notes-file', 'CHANGES.md')
    draft, = [item for item in api('releases?per_page=100') if item['tag_name'] == tag]
    check(draft['draft'] and not draft['prerelease'] and draft['name'] == title and draft['target_commitish'] == sha, 'Release exists or target differs')
    endpoint = 'releases/'+str(draft['id'])
    for a in draft['assets']:
        check(a['name'] in digests and a['digest'] == digests[a['name']], 'Existing draft asset differs')
    names = {a['name'] for a in draft['assets']}
    missing = [str(dist / name) for name in digests if name not in names]
    if missing:
        command('gh', 'release', 'upload', tag, *missing)
    check({a['name']: a['digest'] for a in api(endpoint+'/assets')} == digests, 'Missing or corrupt assets')
    check(api('commits/main')['sha'] == sha, 'Main advanced')
    command('gh', 'release', 'edit', tag, '--draft=false', '--latest')
    release = api('releases/latest')
    check(release['id'] == draft['id'] and api('commits/'+tag)['sha'] == sha, 'Latest or tag target differs')
    check({a['name']: a['digest'] for a in release['assets']} == digests, 'Released asset mismatch')
    print(release['html_url'])
    for item in api('releases?per_page=100'):
        if (item['draft'] and item['tag_name'] == 'signing-'+run and item['target_commitish'] == sha
                and {a['name'] for a in item['assets']} == {'candidate.apk', 'candidate.sha256', 'commit.txt'}):
            command('gh','api','-X','DELETE',f"repos/{repo}/releases/{item['id']}")


if __name__ == '__main__':
    publish()
