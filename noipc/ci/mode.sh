#!/usr/bin/env bash
# Resolve once on the read-only runner. An absent variable never enables publishing.
set -euo pipefail
mode=check
auto=off
if [[ ${AUTO_PUBLISH:-} == true ]]; then auto=on; fi
case "$GITHUB_EVENT_NAME" in
  schedule)
    if [[ $GITHUB_REF == refs/heads/main && $auto == on ]]; then mode=publish; fi ;;
  push)
    if [[ $GITHUB_REF == refs/heads/ci/noipc-arm64 ]]; then mode=trial; fi ;;
  workflow_dispatch)
    case "${REQUESTED_MODE:-}" in
      check|trial) mode=$REQUESTED_MODE ;;
      publish)
        [[ $GITHUB_REF == refs/heads/main ]] || { echo "::error::Publish requires main"; exit 1; }
        mode=publish ;;
      *) echo "::error::Invalid requested mode"; exit 1 ;;
    esac ;;
  *) echo "::error::Unsupported event"; exit 1 ;;
esac
echo "mode=$mode" >> "$GITHUB_OUTPUT"
echo "NoIPC event=$GITHUB_EVENT_NAME mode=$mode scheduled_publish=$auto" | tee -a "$GITHUB_STEP_SUMMARY"
