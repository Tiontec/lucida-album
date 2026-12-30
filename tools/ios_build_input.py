"""On push only, look for an identical iOS tree and Xcode job from a green main build."""
import json
import os
import subprocess
import sys

repo = 'Tiontec/lucida-album'
workflow = '.github/workflows/build.yml'


def command(*args):
    return subprocess.check_output(args, text=True, stderr=subprocess.DEVNULL).strip()


def api(path):
    return json.loads(command('gh', 'api', f'repos/{repo}/actions/{path}'))


def inputs(sha):
    text = command('git', 'show', f'{sha}:{workflow}')
    xcode = text.split('\n  ios:\n', 1)[1].split('\n  android:\n', 1)[0]
    # Only the two routing lines are excluded. All compiler settings and test steps must match.
    xcode = xcode.removeprefix("    needs: plan\n    if: needs.plan.outputs.run == ''\n")
    if not xcode.startswith('    runs-on: macos-26\n'):
        raise ValueError('Unrecognized iOS job')
    return (command('git', 'rev-parse', f'{sha}:ios', f'{sha}:artwork'),
            text.split('\njobs:\n', 1)[0], xcode)


def previous():
    if (os.environ.get('GITHUB_REPOSITORY') != repo or os.environ.get('GITHUB_REF') != 'refs/heads/main'
            or os.environ.get('GITHUB_EVENT_NAME') != 'push'):
        return ''
    current = inputs('HEAD')
    runs = api('workflows/build.yml/runs?branch=main&status=success&event=push&per_page=10')
    for run in runs['workflow_runs']:
        if not (run['head_repository']['full_name'] == repo and run['head_branch'] == 'main'
                and run['path'] == workflow and run['conclusion'] == 'success' and run['event'] == 'push'):
            continue
        sha = run['head_sha']
        if subprocess.run(['git', 'merge-base', '--is-ancestor', sha, 'HEAD'], stderr=subprocess.DEVNULL).returncode:
            continue
        if inputs(sha) != current:
            continue
        run_id = str(int(run['id']))
        jobs = api(f'runs/{run_id}/jobs')['jobs']
        if not any(j['name'] == 'ios' and j['conclusion'] == 'success' for j in jobs):
            continue
        candidates = [a for a in api(f'runs/{run_id}/artifacts')['artifacts']
                      if a['name'] == 'ios' and a['size_in_bytes'] and not a['expired']]
        if len(candidates) == 1:
            return run_id
    return ''


if __name__ == '__main__':
    try:
        result = previous()
    except (IndexError, ValueError, KeyError, subprocess.CalledProcessError):
        print('Unable to confirm a match. Running the full iOS build.', file=sys.stderr)
        result = ''
    print(result)
