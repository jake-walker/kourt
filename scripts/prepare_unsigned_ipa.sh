#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

signed_ipa=${1:-.build/fastlane/Darwin/Kourt.ipa}
unsigned_ipa=${2:-.build/release/Kourt-unsigned.ipa}
test -s "$signed_ipa"

work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT
ditto -x -k "$signed_ipa" "$work_dir"
test -d "$work_dir/Payload/Kourt.app"

# The TestFlight IPA has already been built. Remove signatures from all nested
# code and discard the provisioning profiles before publishing a copy.
while IFS= read -r -d '' bundle; do
  if codesign --display "$bundle" >/dev/null 2>&1; then
    codesign --remove-signature "$bundle"
  fi
done < <(find "$work_dir/Payload" -depth -type d \( -name '*.app' -o -name '*.appex' -o -name '*.framework' -o -name '*.bundle' -o -name '*.xpc' \) -print0)

while IFS= read -r -d '' item; do
  if codesign --display "$item" >/dev/null 2>&1; then
    codesign --remove-signature "$item"
  fi
done < <(find "$work_dir/Payload" -type f -print0)

find "$work_dir/Payload" -name embedded.mobileprovision -type f -delete
find "$work_dir/Payload" -name _CodeSignature -type d -prune -exec rm -rf {} +

if find "$work_dir/Payload" \( -name embedded.mobileprovision -o -name _CodeSignature \) -print -quit | grep -q .; then
  echo "IPA still contains signing material" >&2
  exit 1
fi
while IFS= read -r -d '' item; do
  if codesign --display "$item" >/dev/null 2>&1; then
    echo "IPA still contains a signature: $item" >&2
    exit 1
  fi
done < <(find "$work_dir/Payload" -type f -print0)

mkdir -p "$(dirname "$unsigned_ipa")"
ditto -c -k --sequesterRsrc --keepParent "$work_dir/Payload" "$unsigned_ipa"
