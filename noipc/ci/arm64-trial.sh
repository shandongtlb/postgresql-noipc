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
sudo env DEBIAN_FRONTEND=noninteractive apt-get -o Acquire::Retries=3 -y --no-install-recommends install \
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
# The disposable Kali root has its own APT configuration.
echo 'Acquire::Retries "3";' | sudo tee "$rootfs/etc/apt/apt.conf.d/80-noipc-retries" >/dev/null
df -h .
args=(--trial --state "$state/update" --rootfs "$rootfs")
if [[ ${CHECK_ONLY:-false} == true ]]; then
  args+=(--check)
else
  args+=(--stage "$RUNNER_TEMP/candidate")
  if [[ $GITHUB_EVENT_NAME == schedule ]]; then args+=(--if-changed); fi
fi
"${as_root[@]}" python3 noipc/packaging/update.py "${args[@]}"
# Do not report an interrupted check as a successful no-op.
result=$(sudo python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["status"])' "$state/update/last-run.json")
echo "NoIPC result=$result" | tee -a "$GITHUB_STEP_SUMMARY"
if [[ ${CHECK_ONLY:-false} == true ]]; then
  [[ $result == up-to-date || $result == update-available ]]
  [[ ! -e $RUNNER_TEMP/candidate/refs.json ]]
  exit 0
fi
if [[ $result == up-to-date && $GITHUB_EVENT_NAME == schedule ]]; then exit 0; fi
if [[ $result == trial-passed && -f $RUNNER_TEMP/candidate/refs.json ]]; then
  (
    cd "$RUNNER_TEMP/candidate"
    git -C "$GITHUB_WORKSPACE" bundle verify "$PWD/source.bundle"
    cd archive
    sha256sum --strict -c SHA256SUMS >/dev/null
    test ! -e dists/stable/InRelease
    test ! -e dists/stable/Release.gpg
    echo "release_hash=$(sha256sum dists/stable/Release | cut -d' ' -f1)" >> "$GITHUB_OUTPUT"
  )
  RELEASE_HASH=$(sha256sum "$RUNNER_TEMP/candidate/archive/dists/stable/Release" | cut -d' ' -f1)
  export RELEASE_HASH
  python3 noipc/ci/publish.py "$RUNNER_TEMP/candidate"
  echo 'staged=true' >> "$GITHUB_OUTPUT"
else
  echo '::error::Incomplete trial or missing handoff'
  exit 1
fi
