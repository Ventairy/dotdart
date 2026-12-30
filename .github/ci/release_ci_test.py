from datetime import datetime, timezone
import unittest
from unittest.mock import Mock

from release_ci import ReleaseCi


class ReleaseCiTest(unittest.TestCase):
    def setUp(self):
        repo = {'full_name': 'owner/repo'}
        self.pull = {
            'number': 7, 'merge_commit_sha': 'tag', 'merged_at': '2026-01-02T12:00:00Z',
            'base': {'ref': 'main'}, 'head': {'repo': repo, 'sha': 'head'},
        }
        self.run = {
            'id': 42, 'event': 'pull_request', 'head_sha': 'head', 'head_repository': repo,
            'path': '.github/workflows/ci.yml', 'created_at': '2026-01-02T11:00:00Z',
            'conclusion': 'success',
        }
        merge = 'a' * 40
        self.step = {'name': f'Require every selected CI job for PR #7 at {merge}',
                     'conclusion': 'success'}
        self.native = {'name': 'Android native', 'conclusion': 'success'}
        self.jobs = {'total_count': 2, 'jobs': [
            self.native, {'name': 'Required', 'conclusion': 'success', 'steps': [self.step]},
        ]}
        self.tested = {'tree': {'sha': 'tree'}, 'parents': [{'sha': 'base'}, {'sha': 'head'}]}
        self.responses = {
            'commits/tag/pulls': [self.pull],
            'actions/workflows/ci.yml/runs?event=pull_request&head_sha=head&per_page=1':
                {'workflow_runs': [self.run]},
            'actions/runs/42/jobs?per_page=100': self.jobs,
            f'git/commits/{merge}': self.tested,
            'git/commits/tag': {'tree': {'sha': 'tree'}, 'parents': [{'sha': 'base'}]},
        }
        self.check = ReleaseCi('owner/repo', 'tag', datetime(2026, 1, 2, 13, tzinfo=timezone.utc))
        self.check.api = Mock(side_effect=self.responses.__getitem__)

    def test_when_squash_merge_preserves_the_tested_tree_it_should_reuse_full_ci(self):
        self.assertEqual(self.check.verified_run(), 42)

    def test_when_evidence_is_incomplete_it_should_require_full_ci(self):
        for item, key, value in [
            (self.responses, 'commits/tag/pulls', []),
            (self.pull, 'merge_commit_sha', 'other'),
            (self.pull, 'merged_at', None),
            (self.pull['base'], 'ref', 'other'),
            (self.pull['head'], 'repo', {'full_name': 'fork/repo'}),
            (self.run, 'head_repository', {'full_name': 'fork/repo'}),
            (self.run, 'created_at', '2026-01-01T12:59:59Z'),
            (self.run, 'event', 'workflow_dispatch'),
            (self.run, 'path', '.github/workflows/other.yml'),
            (self.run, 'head_sha', 'other'),
            (self.run, 'conclusion', 'failure'),
            (self.jobs, 'total_count', 3),
            (self.native, 'conclusion', 'skipped'),
            (self.native, 'conclusion', 'cancelled'),
            (self.step, 'name', 'Require every selected CI job'),
            (self.step, 'conclusion', 'skipped'),
            (self.tested['tree'], 'sha', 'other'),
            (self.tested['parents'][0], 'sha', 'other'),
            (self.tested['parents'][1], 'sha', 'other'),
        ]:
            with self.subTest(key=key, value=value):
                original = item[key]
                item[key] = value
                try:
                    self.assertIsNone(self.check.verified_run())
                finally:
                    item[key] = original
