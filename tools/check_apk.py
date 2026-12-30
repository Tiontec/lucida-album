"""Verify the album identity, release flags, permissions and pinned certificate."""
import os, re, sys, subprocess
from pathlib import Path
from versions import version, build

def check(value, name):
    if not value: raise SystemExit("APK verification failed: "+name)

sdk=Path(os.environ['ANDROID_HOME'])/'build-tools'
dirs=[d for d in sdk.iterdir() if re.fullmatch(r'\d+\.\d+\.\d+',d.name) and (d/'apksigner').is_file()]
tools=max(dirs,key=lambda d: tuple(map(int,d.name.split('.'))))
apk=Path(sys.argv[1])
def run(cmd,*args):
    return subprocess.check_output([str(tools/cmd),*args,str(apk)],text=True)
run('zipalign','-c','-P','16','4')
info=run('aapt','dump','badging')
check(f"package: name='com.lucida.album.android' versionCode='{build}' versionName='{version}'" in info,'applicationId/version')
check('application-debuggable' not in info and "application-label:'澄影相册'" in info,'label and debuggable')
check(not re.search(r'android.permission.(CAMERA|RECORD_AUDIO|ACCESS_FINE_LOCATION|ACCESS_COARSE_LOCATION)',info),'camera permissions')
if '--signed' in sys.argv:
    proof=run('apksigner','verify','--verbose','--print-certs')
    pin=Path('tools/android-cert.sha256').read_text().strip()
    check(re.fullmatch('[a-f0-9]{64}',pin) and 'certificate SHA-256 digest: '+pin in proof,'pinned certificate')
    check('Number of signers: 1' in proof and 'Verified using v2 scheme (APK Signature Scheme v2): true' in proof,'V2 signature')
    print(proof)
