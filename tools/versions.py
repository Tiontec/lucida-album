"""Check independent app identities and versions before creating release assets."""
import re
from pathlib import Path

def read(path, pattern):
    matches = re.findall(pattern, Path(path).read_text())
    if len(matches) != 1:
        raise ValueError(f"Expected one match for {pattern} in {path}")
    return matches[0]

project, gradle = 'ios/project.yml', 'android/app/build.gradle.kts'
version = read(project, r'MARKETING_VERSION: "(\d+\.\d+\.\d+)"')
build = read(project, r'CURRENT_PROJECT_VERSION: "([1-9]\d*)"')
tag = 'v' + version
if (version, build) != (read(gradle,r'versionName = "(\d+\.\d+\.\d+)"'), read(gradle,r'versionCode = (\d+)')):
    raise SystemExit('iOS / Android versions differ')
if __name__=='__main__':
    print(tag)
