"""Check the handoff from the read-only builder and publish only a signed pair of refs."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

repo = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(repo / 'noipc/packaging'))
from update import output, run, pool_hashes, publish

FPR = '8404657F5B03D8A975D4572BD95D2C6AD8196DBD'
URL = 'https://github.com/shandongtlb/postgresql-noipc.git'

def require(ok, why):
    if not ok:
        raise SystemExit(why)

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def verify_archive(archive):
    require((archive/'SIGNING-KEY-FINGERPRINT').read_text().strip() == FPR, 'Wrong key identity')
    trusted = repo / 'noipc/packaging/postgresql-noipc-archive-keyring.asc'
    key = subprocess.check_output(['gpg','--batch','--dearmor'],input=trusted.read_bytes())
    require(key == (archive/'postgresql-noipc-archive-keyring.gpg').read_bytes(), 'Unexpected signing key')
    run(['sha256sum','--strict','--quiet','-c','SHA256SUMS'], cwd=archive)
    release = archive/'dists/stable/Release'
    require(digest(release) == os.environ['RELEASE_HASH'], 'Release digest mismatch')
    require(release.read_text().startswith('Origin: PostgreSQL-NoIPC\n'), 'Wrong archive origin')
    return release, key

def sign_check(release, key, signatures, tmp):
    keyring = tmp / 'trusted.gpg'
    keyring.write_bytes(key)
    stable = release.parent
    for name in ('InRelease','Release.gpg'):
        require(not (stable/name).exists(), 'Unexpected existing signature')
        shutil.copyfile(signatures/name,stable/name)
    verify = ['gpg','--no-options','--batch','--homedir',tmp,'--no-default-keyring',
              '--keyring',keyring,'--status-fd','1','--no-auto-key-retrieve']
    def check(args):
        statuses=output(verify+args).splitlines()
        require(any(line.startswith('[GNUPG:] VALIDSIG '+FPR+' ') for line in statuses),
                'Missing signature from pinned signer')
    check(['--verify',stable/'Release.gpg',release])
    verified = tmp/'Release'
    check(['--output',verified,'--decrypt',stable/'InRelease'])
    require(verified.read_bytes() == release.read_bytes(), 'Inline signature and Release differ')
    archive = stable.parent.parent
    with (archive/'SHA256SUMS').open('a') as sums:
        for name in ('InRelease','Release.gpg'):
            sums.write(f'{digest(stable/name)}  dists/stable/{name}\n')
    run(['sha256sum','--strict','--quiet','-c','SHA256SUMS'],cwd=archive)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('candidate',type=Path)
    parser.add_argument('--signatures',type=Path)
    args=parser.parse_args()
    stage=args.candidate.resolve()
    require(not any(p.is_symlink() for p in stage.rglob('*')), 'Symlink in candidate')
    refs=json.loads((stage/'refs.json').read_text())
    require(all(re.fullmatch('[0-9a-f]{40}',refs[k]) for k in ['head','main','apt']), 'Invalid SHA')
    git=['git','-C',repo]
    require(refs['main']==os.environ['GITHUB_SHA']==output(git+['rev-parse','HEAD']), 'Stale build')
    archive=stage/'archive'
    release,key=verify_archive(archive)
    run(git+['bundle','verify',stage/'source.bundle'])
    run(git+['fetch','--no-tags',stage/'source.bundle','HEAD'])
    head=output(git+['rev-parse','FETCH_HEAD'])
    require(head==refs['head'], 'Unexpected source head')
    run(git+['merge-base','--is-ancestor',refs['main'],head])
    run(git+['diff','--exit-code','--quiet',refs['main'],head,'--','.github','noipc/ci',
             'noipc/packaging',':(exclude)noipc/packaging/manifest.json',':(exclude)noipc/packaging/published.json'])
    record=json.loads(output(git+['show',f'{head}:noipc/packaging/published.json']))
    latest=json.loads(output(git+['show',f'{head}:noipc/verification/latest-update.json']))
    require(record['package_hashes']==pool_hashes(archive), 'Package set changed')
    require(record['archive_keyring_sha256']==digest(archive/'postgresql-noipc-archive-keyring_all.deb'),
            'Bootstrap digest mismatch')
    require(all(latest[k]==v for k,v in record.items()), 'Verification record differs')
    for test,count in [('apt_checks',13),('core_crash_lock_checks',13),('systemd_ipc_checks',4)]:
        require(latest['tests'][test]>=count, 'Missing integration checks')
    if not args.signatures:
        print('Verified unsigned handoff, no remote writes')
        return
    require(os.environ.get('GITHUB_REF')=='refs/heads/main'
            and os.environ.get('GITHUB_REPOSITORY')=='shandongtlb/postgresql-noipc', 'Only main can publish')
    require(output(git+['remote','get-url','--push','origin'])==URL,'Wrong destination')
    with tempfile.TemporaryDirectory() as td:
        tmp=Path(td)
        sign_check(release,key,args.signatures,tmp)
        run(['python3',repo/'noipc/packaging/test-apt-policy.py',archive])
        run(git+['checkout','--detach',head])
        require(os.environ.get('NOIPC_PUSH_TOKEN'), 'Missing push permission')
        # Credentials apply to the final HTTPS push only. Never write them to Git config.
        helper=tmp/'askpass'
        helper.write_text('#!/bin/sh\ncase "$1" in *Username*) echo x-access-token;; *Password*) printf "%s\\n" "$NOIPC_PUSH_TOKEN";; *) exit 1;; esac\n')
        helper.chmod(0o700)
        os.environ['GIT_ASKPASS']=str(helper)
        os.environ['GIT_TERMINAL_PROMPT']='0'
        published=publish(repo,archive,tmp,refs['main'],refs['apt'])
        print('Published',record['noipc_binary_version'],published)

if __name__=='__main__':
    main()
