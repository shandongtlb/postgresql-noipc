#!/usr/bin/env bash
# Run locally on the original signing machine. No file containing private key data is created.
set +x
set -euo pipefail
export GH_HOST=github.com
unset GH_DEBUG
repo=shandongtlb/postgresql-noipc
envname=noipc-release
key=NOIPC_APT_SIGNING_KEY
fingerprint=8404657F5B03D8A975D4572BD95D2C6AD8196DBD
home=${1:-/opt/postgresql-noipc/noipc/keys-private/apt}
command -v gh >/dev/null || { echo 'Install GitHub CLI (gh) and run gh auth login -h github.com first.' >&2; exit 1; }
command -v python3 >/dev/null
gh auth status -h github.com >/dev/null 2>&1 || { echo 'Run gh auth login -h github.com first.' >&2; exit 1; }
[[ $(gh api user --jq .login) == shandongtlb ]] || { echo 'Select the shandongtlb account in gh first.' >&2; exit 1; }
[[ $(gh api "repos/$repo" --jq .id) == 1437891872 ]]
gpgcmd=(gpg)
if [[ $EUID -ne 0 ]]; then gpgcmd=(sudo gpg); fi
gpgcmd+=(--homedir "$home" --batch --no-tty --pinentry-mode error)
# Confirm that the local signer can work unattended using the pinned identity.
printf '%s\n' 'NoIPC migration local signing check' |
  "${gpgcmd[@]}" --local-user "$fingerprint!" --detach-sign --output - > /dev/null
api="repos/$repo/environments/$envname"
envs=$(gh api --paginate "repos/$repo/environments?per_page=100" --jq '.environments[].name')
if ! grep -Fxiq "$envname" <<<"$envs"; then
  gh api --method PUT "$api" --input - --silent <<'JSON'
{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}
JSON
  gh api --method POST "$api/deployment-branch-policies" -f name=main -f type=branch --silent
fi
# Never weaken or replace existing rules. Require exactly one branch and no tags.
gh api "$api" | python3 -c '
import json,sys
p=json.load(sys.stdin).get("deployment_branch_policy") or {}
if not p.get("custom_branch_policies") or p.get("protected_branches"): sys.exit("Restrict noipc-release to main first.")
'
gh api "$api/deployment-branch-policies" | python3 -c '
import json,sys
p=json.load(sys.stdin)
rules=p["branch_policies"]
if p["total_count"]!=1 or len(rules)!=1 or rules[0]["name"]!="main" or rules[0].get("type")!="branch":
    sys.exit("Expected exactly one deployment branch rule for main.")
'
names=$(gh secret list --repo "$repo" --env "$envname" --json name --jq '.[].name')
if grep -Fxq "$key" <<<"$names"; then
  echo 'An environment secret already exists. No change made.'
  exit 0
fi
echo "Target: github.com/$repo  Environment: $envname (main only)"
echo "Key: $fingerprint  Secret name: $key"
read -r -p "Type UPLOAD to store the existing signing key there: " answer </dev/tty
[[ $answer == UPLOAD ]] || exit 1
# Buffer in memory until export succeeds so a failed export never sets an empty secret.
material=$("${gpgcmd[@]}" --armor --export-secret-keys "$fingerprint")
[[ $material == '-----BEGIN PGP PRIVATE KEY BLOCK-----'* && $material == *'-----END PGP PRIVATE KEY BLOCK-----' ]]
printf '%s\n' "$material" | gh secret set "$key" --env "$envname" --repo "$repo"
unset material
gh secret list --repo "$repo" --env "$envname" --json name --jq '.[].name' | grep -Fx "$key"
echo 'Environment secret configured. No publishing job was started. Timer unchanged.'
