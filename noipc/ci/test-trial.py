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
    def test_retry_only_upstream_fetch(self):
        failed = subprocess.CalledProcessError(128, 'git fetch')
        with patch.object(update, 'run', side_effect=[failed, None]) as run, patch.object(update.time, 'sleep') as sleep:
            update.fetch_upstream('/repo', 'tag', 'REL_18_7')
            expected = ['git', '-C', '/repo', 'fetch', '--no-tags', 'upstream', 'tag', 'REL_18_7']
            self.assertEqual([args.args[0] for args in run.call_args_list], [expected, expected])
            sleep.assert_called_once_with(5)
        with patch.object(update, 'run', side_effect=failed) as run, patch.object(update.time, 'sleep') as sleep:
            with self.assertRaises(subprocess.CalledProcessError):
                update.fetch_upstream('/repo', 'REL_18_STABLE')
            self.assertEqual(run.call_count, 3)
            self.assertEqual([args.args[0] for args in sleep.call_args_list], [5, 20])
        with patch.object(update, 'run', side_effect=subprocess.CalledProcessError(1, 'git fetch')) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                update.fetch_upstream('/repo', 'REL_18_STABLE')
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
