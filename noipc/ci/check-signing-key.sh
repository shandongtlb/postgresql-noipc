#!/usr/bin/env bash
# Run on the original packaging host. Print no secret key material.
set -euo pipefail
home=${1:-/opt/postgresql-noipc/noipc/keys-private/apt}
fpr=8404657F5B03D8A975D4572BD95D2C6AD8196DBD
[[ -d $home ]] || { echo "MISSING_DIRECTORY: $home"; exit 2; }
[[ -r $home && -x $home ]] || { echo "UNREADABLE: $home"; exit 3; }
if ! gpg --homedir "$home" --batch --no-auto-check-trustdb --with-colons \
      --list-secret-keys "$fpr" 2>/dev/null |
    awk -F: -v f="$fpr" '
        $1=="sec" {primary=1; localkey=($15=="+"); next}
        $1=="ssb" {primary=0}
        $1=="fpr" && primary && $10==f && localkey {found=1}
        END {exit !found}'; then
    echo "LOCAL_PRIMARY_KEY_NOT_CONFIRMED: $home"
    exit 4
fi
echo "LOCAL_PRIMARY_KEY_PRESENT: $fpr"
echo "This is a metadata check only. No signing or export was attempted."
