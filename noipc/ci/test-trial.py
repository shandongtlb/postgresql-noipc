"""Check NoIPC trial signing, release rejection, and no-push dry runs."""
from pathlib import Path
import json
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

packaging = Path(__file__).resolve().parents[1] / 'packaging'
sys.path.insert(0, str(packaging))
import update

class TrialTests(unittest.TestCase):
    def test_mode(self):
        for event, branch, auto, requested, expected in [
            ('schedule', 'main', '', '', 'check'),
            ('schedule', 'main', 'false', '', 'check'),
            ('schedule', 'main', 'true', '', 'publish'),
            ('schedule', 'other', 'true', '', 'check'),
            ('push', 'main', 'true', '', 'check'),
            ('push', 'ci/noipc-arm64', 'true', '', 'trial'),
            ('workflow_dispatch', 'main', 'true', 'check', 'check'),
            ('workflow_dispatch', 'main', 'true', 'trial', 'trial'),
            ('workflow_dispatch', 'main', '', 'publish', 'publish'),
            ('workflow_dispatch', 'other', 'true', 'publish', None),
            ('workflow_dispatch', 'main', 'true', 'invalid', None),
        ]:
            with self.subTest(event=event, branch=branch, auto=auto, requested=requested), tempfile.TemporaryDirectory() as tmp:
                output = Path(tmp)/'output'
                env = dict(GITHUB_EVENT_NAME=event, GITHUB_REF='refs/heads/'+branch,
                           AUTO_PUBLISH=auto, REQUESTED_MODE=requested,
                           GITHUB_OUTPUT=str(output), GITHUB_STEP_SUMMARY=tmp+'/summary')
                run = subprocess.run(['bash', Path(__file__).with_name('mode.sh')], env=env, capture_output=True)
                if expected is None:
                    self.assertNotEqual(run.returncode, 0)
                    self.assertFalse(output.exists())
                else:
                    self.assertEqual(run.returncode, 0, run.stderr)
                    self.assertEqual(output.read_text().strip(), 'mode='+expected)

    def test_upstream_recovery(self):
        failed = subprocess.CalledProcessError(128, 'git fetch')
        branch = 'refs/heads/REL_18_STABLE'
        dst = 'refs/remotes/upstream/REL_18_STABLE'
        tag = 'refs/tags/REL_18_7'
        oid = 'a' * 40
        with patch.object(update, 'run', side_effect=[failed, None]) as run, patch.object(update.time, 'sleep') as sleep:
            update.fetch_upstream('/repo', tag, tag)
            expected = ['git', '-C', '/repo', 'fetch', '--no-tags', 'upstream', f'{tag}:{tag}']
            self.assertEqual([args.args[0] for args in run.call_args_list], [expected, expected])
            sleep.assert_called_once_with(5)
        for src, target, force in ((branch, dst, '+'), (tag, tag, '')):
            with (patch.object(update, 'run', side_effect=[failed, failed, None]) as run,
                  patch.object(update.time, 'sleep'),
                  patch.object(update, 'output', side_effect=[f'{oid}\t{src}', oid]) as output):
                update.fetch_upstream('/repo', src, target)
                self.assertEqual(output.call_args_list[0].args[0][-2:], ['upstream', src])
                self.assertEqual(run.call_args.args[0][-2:], [update.PG_MIRROR, f'{force}{oid}:{target}'])
        for record, actual in [('invalid', oid), (f'{oid}\t{tag}', oid), (f'{oid}\t{branch}', 'b'*40)]:
            with (patch.object(update, 'run', side_effect=[failed, failed, None]),
                  patch.object(update.time, 'sleep'),
                  patch.object(update, 'output', side_effect=[record, actual]),
                  self.assertRaises(RuntimeError)):
                update.fetch_upstream('/repo', branch, dst)
        with patch.object(update, 'run', side_effect=subprocess.CalledProcessError(1, 'git fetch')) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                update.fetch_upstream('/repo', branch, dst)
            run.assert_called_once()

    def test_isolated_signer(self):
        with tempfile.TemporaryDirectory() as tmp:
            archive = Path(tmp)
            release = archive / 'dists/stable/Release'
            release.parent.mkdir(parents=True)
            release.write_text('Suite: stable\n')
            homes = []
            def create(home, extra):
                homes.append(home)
                self.assertEqual(extra, ['--trial'])
                gpg = ['gpg', '--homedir', str(home), '--batch']
                keys = subprocess.check_output(gpg + ['--with-colons', '--list-keys'], text=True)
                self.assertIn('NoIPC CI TEST ONLY <test@example.invalid>', keys)
                self.assertNotIn('8404657F5B03D8A975D4572BD95D2C6AD8196DBD', keys)
                with self.assertRaises((subprocess.CalledProcessError, RuntimeError)):
                    update.require_release_key(home)
                subprocess.run(gpg + ['--output',release.with_name('InRelease'),'--clearsign',release],check=True)
            update.trial_sign(archive,create)
            self.assertFalse(homes[0].exists())

    def test_checks_and_trials_do_not_publish(self):
        for options in (['--check'], ['--trial','--check'], ['--trial']):
            with self.subTest(options=options), tempfile.TemporaryDirectory() as tmp:
                repo = Path(tmp)
                state = repo / 'state'
                manifest = json.loads((packaging/'manifest.json').read_text())
                prior = json.loads((packaging/'published.json').read_text())
                def output(argv, **kw):
                    if 'show' in argv:
                        return json.dumps(manifest if argv[-1].endswith('manifest.json') else prior)
                    return 'a' * 40
                def run(argv,**kw):
                    self.assertFalse({'push','commit'} & set(argv))
                    if 'worktree' in argv:
                        for sub in ('packaging','verification'):
                            (state/'worktree/noipc'/sub).mkdir(parents=True)
                    if 'test-packages.py' in str(argv):
                        (state/'tests').mkdir()
                        (state/'tests/result.json').write_text('{}')
                        for log in ('apt-install','apt-systemd','core-integration'):
                            (state/'tests'/f'{log}.log').write_text('PASS: simulated\n')
                args = ['update.py','--repo',str(repo),'--rootfs',str(repo/'root'),
                        '--state',str(state),*options]
                real_run = subprocess.run
                def local_check(argv, **kw):
                    if argv[0] == 'dpkg':
                        return real_run(argv, **kw)
                    if argv[0] == 'git' and 'rev-parse' in argv:
                        return subprocess.CompletedProcess(argv, 0)
                    raise AssertionError(argv)
                with (patch.object(sys,'argv',args), patch.object(update.os,'geteuid',return_value=0),
                      patch.object(update,'output',side_effect=output), patch.object(update,'run',side_effect=run),
                      patch.object(update,'discover',return_value=manifest), patch.object(update,'fingerprint',return_value='test'),
                      patch.object(update,'require_release_key',side_effect=AssertionError('release key touched')),
                      patch.object(update,'trial_sign') as trial, patch.object(update,'publish') as publish,
                      patch.object(update.subprocess,'run',side_effect=local_check)):
                    update.main()
                    publish.assert_not_called()
                    self.assertEqual(trial.call_count, int('--check' not in options))
                    expected = 'update-available' if '--check' in options else 'trial-passed'
                    self.assertEqual(json.loads((state/'last-run.json').read_text())['status'], expected)

if __name__ == '__main__':
    unittest.main()
