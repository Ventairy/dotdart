"""Reuse only complete CI for the exact tree merged into main."""
from datetime import datetime, timedelta, timezone
import json
import os
import re
import subprocess


class ReleaseCi:
    def __init__(self, repository, commit, now):
        self.repository = repository
        self.commit = commit
        self.now = now

    def api(self, path):
        return json.loads(subprocess.check_output(
            ['gh', 'api', f'repos/{self.repository}/{path}'], timeout=20,
        ))

    def verified_run(self):
        pulls = self.api(f'commits/{self.commit}/pulls')
        for pull in pulls:
            if (pull['merge_commit_sha'] != self.commit or not pull['merged_at']
                    or pull['base']['ref'] != 'main'
                    or pull['head']['repo']['full_name'] != self.repository):
                continue
            head = pull['head']['sha']
            runs = self.api(
                f'actions/workflows/ci.yml/runs?event=pull_request&head_sha={head}&per_page=1'
            )['workflow_runs']
            if not runs:
                return None
            run = runs[0]
            if (run['head_repository']['full_name'] != self.repository
                    or run['head_sha'] != head or run['event'] != 'pull_request'
                    or run['path'] != '.github/workflows/ci.yml'
                    or run['conclusion'] != 'success'
                    or self.now - datetime.fromisoformat(run['created_at'].replace('Z', '+00:00')) > timedelta(days=1)):
                return None
            jobs = self.api(f"actions/runs/{run['id']}/jobs?per_page=100")
            if (len(jobs['jobs']) != jobs['total_count']
                    or any(job['conclusion'] != 'success' for job in jobs['jobs'])):
                return None
            # The run's head SHA identifies the PR branch, not the merge tested
            # by checkout. Read that SHA from the GitHub-rendered gate step.
            for job in jobs['jobs']:
                if job['name'] != 'Required':
                    continue
                for step in job['steps']:
                    match = re.fullmatch(
                        rf"Require every selected CI job for PR #{pull['number']} at ([0-9a-f]{{40}})",
                        step['name'],
                    )
                    if match and step['conclusion'] == 'success':
                        tested = self.api(f'git/commits/{match[1]}')
                        release = self.api(f'git/commits/{self.commit}')
                        if (tested['tree']['sha'] == release['tree']['sha']
                                and [p['sha'] for p in tested['parents']]
                                == [release['parents'][0]['sha'], head]):
                            return run['id']
        return None


if __name__ == '__main__':
    check = ReleaseCi(os.environ['GITHUB_REPOSITORY'], os.environ['GITHUB_SHA'],
                      datetime.now(timezone.utc))
    try:
        verified = check.verified_run()
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, IndexError, TypeError):
        print('Could not verify previous CI. Running full validation.')
        verified = None
    if verified:
        print(f'Reusing full CI run {verified} for the release tree.')
    else:
        print('Full CI required for this release.')
    with open(os.environ['GITHUB_OUTPUT'], 'a') as output:
        print(f'reuse={str(bool(verified)).lower()}', file=output)
