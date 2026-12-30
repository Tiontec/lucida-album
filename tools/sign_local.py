"""Create a public signing block for the exact tested Android release artifact.
Run from a reviewed checkout on the owner's machine. No key is sent to GitHub.
"""
import argparse, base64, hashlib, json, os, re, subprocess, tempfile
from pathlib import Path
from attach_signature import layout, attach
from versions import build, version

def command(*args):
    return subprocess.check_output(args, text=True).strip()

def require(ok, msg):
    if not ok:
        raise SystemExit(msg)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("run",type=int)
    parser.add_argument("candidate",type=Path)
    parser.add_argument("output",type=Path)
    parser.add_argument("--keystore",type=Path,default=Path.home()/".lucida-album/keys/android-release.p12")
    parser.add_argument("--pass-file",type=Path,default=Path.home()/".config/lucida-album/android-release.pass")
    args=parser.parse_args()
    repo='Tiontec/lucida-album'
    def api(path):
        return json.loads(command('gh','api','repos/'+repo+'/'+path))
    source=command("git","rev-parse","HEAD")
    run=api("actions/runs/"+str(args.run))
    require(run["conclusion"]=="success" and run["head_branch"]=="main" and run["path"]==".github/workflows/build.yml"
        and run["head_sha"]==source==api("commits/main")["sha"],"构建来源或状态不符")
    draft,=[x for x in api("releases?per_page=100") if x["draft"] and x["tag_name"]=="signing-"+str(args.run)]
    candidate,=[a for a in draft["assets"] if a["name"]=="candidate.apk"]
    data=args.candidate.read_bytes()
    require(candidate["digest"]=="sha256:"+sha(data) and draft["target_commitish"]==source,"原始文件与构建不符")
    command('zipalign','-c','4',str(args.candidate))
    info=command('aapt','dump','badging',str(args.candidate))
    require(f"package: name='com.lucida.album.android' versionCode='{build}' versionName='{version}'" in info
        and "application-debuggable" not in info,"包名、版本或调试标识有误")
    cert=Path("tools/android-cert.sha256").read_text().strip()
    require(re.fullmatch("[0-9a-f]{64}",cert),"证书指纹无效")
    with tempfile.TemporaryDirectory() as tmp:
        out=Path(tmp)/'signed.apk'
        command("apksigner","sign","--ks",str(args.keystore),"--ks-key-alias","lucida-album","--ks-pass","file:"+str(args.pass_file),
                "--alignment-preserved","true","--v1-signing-enabled","false","--v2-signing-enabled","true","--v3-signing-enabled","false","--v4-signing-enabled","false",
                "--out",str(out),str(args.candidate))
        verification=command("apksigner","verify","--verbose","--print-certs",str(out))
        require("certificate SHA-256 digest: "+cert in verification and "Number of signers: 1" in verification and
                "Verified using v2 scheme (APK Signature Scheme v2): true" in verification,"签名验证失败")
        signed=out.read_bytes()
        block=signed[layout(data)[0]:layout(signed)[0]]
        require(attach(data,block)==signed,"签名后存在额外变动")
        proof=dict(run=args.run,source=source,before=sha(data),after=sha(signed),block=base64.b64encode(block).decode('ascii'))
        with args.output.open("x") as stream:
            json.dump(proof,stream,indent=2)
        print("Verified",source,proof["after"],cert)

if __name__=="__main__":
    main()
