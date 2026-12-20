#!/usr/bin/env bash
# Only run on an ephemeral GitHub ARM64 VM. No real signing material or push token.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && ${RUNNER_ENVIRONMENT:-} == github-hosted ]]
[[ $(dpkg --print-architecture) == arm64 && $(id -u) != 0 ]]
cd "$(git rev-parse --show-toplevel)"
[[ $(git rev-parse HEAD) == "$GITHUB_SHA" ]]
git config remote.origin.pushurl file:///dev/null
git config user.name 'NoIPC trial'
git config user.email 'noipc-trial@example.invalid'
git remote add upstream https://git.postgresql.org/git/postgresql.git
df -h .
sudo apt-get -o Acquire::Retries=3 update
sudo env DEBIAN_FRONTEND=noninteractive apt-get -y --no-install-recommends install \
  mmdebstrap build-essential binutils dpkg-dev devscripts debhelper dh-exec \
  apt-utils gnupg curl ca-certificates bzip2 xz-utils rsync systemd-container \
  util-linux git python3 fakeroot
sudo systemctl start systemd-machined.service
python3 noipc/packaging/test-install-guard.py
python3 noipc/packaging/test-update-publish.py
python3 noipc/ci/test-trial.py
state=$(mktemp -d /var/tmp/noipc-ci.XXXXXXXX)
rootfs="$state/kali"
# Read-only HTTP requests use HTTPS for both source remotes. No credentials are needed.
as_root=(sudo env "GIT_CONFIG_COUNT=1" "GIT_CONFIG_KEY_0=safe.directory" "GIT_CONFIG_VALUE_0=$PWD" PG_JOBS=4)
finish() {
  local rc=$?
  set +e
  df -h .
  if ((rc != 0)); then
    sudo find "$PWD/noipc/logs/packaging" "$state/update/worktree/noipc/logs/packaging" \
        "$state/update/tests" \
        -maxdepth 1 -type f -name '*.log' -print -exec tail -n 45 {} \; 2>/dev/null
    for log in apt-policy apt-install-guard source-version-tests apt-dist-upgrade; do
      file="$state/update/worktree/noipc/verification/$log.log"
      if sudo test "$file" -nt "$state/update/run.lock"; then sudo tail -n 40 "$file"; fi
    done
  fi
  if sudo test -f "$state/update/last-run.json"; then
    sudo cat "$state/update/last-run.json" | tee -a "$GITHUB_STEP_SUMMARY"
  fi
  exit "$rc"
}
trap finish EXIT
"${as_root[@]}" PG_BUILD_ROOTFS="$rootfs" PG_NOIPC_BOOTSTRAP_ONLY=1 bash noipc/packaging/build-debs.sh
df -h .
args=(--trial --state "$state/update" --rootfs "$rootfs")
if [[ ${CHECK_ONLY:-false} == true ]]; then args+=(--check); fi
"${as_root[@]}" python3 noipc/packaging/update.py "${args[@]}"
