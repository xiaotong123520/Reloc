#!/usr/bin/env bash
# CI guard (idea from hankinsus/MFi-v3): fail if any MFi credential or private
# key material is present in the repository tree. Run from the repo root:
#   bash scripts/check-no-credentials.sh
set -u

cd "$(dirname "$0")/.." || exit 2

fail=0

# 1. Known credential file names anywhere in the tree (except .git).
while IFS= read -r -d '' file; do
  echo "::error::Credential file must not be committed: $file"
  fail=1
done < <(find . -path ./.git -prune -o -type f \( \
  -name 'certificate.p7b' -o -name 'identity.pk8' \
  -o -name '*.p12' -o -name '*.pfx' -o -name '*.pk8' -o -name '*.p7b' \
  -o -name '*.mobileprovision' -o -name '*.provisionprofile' \
  -o -name '*.keychain' -o -name '*.keychain-db' \
  \) -print0)

# 2. Non-empty files under Reloc/Resources/MFi/ other than .gitkeep.
if [ -d Reloc/Resources/MFi ]; then
  while IFS= read -r -d '' file; do
    if [ -s "$file" ]; then
      echo "::error::Non-empty file under Reloc/Resources/MFi/ must not be committed: $file"
      fail=1
    fi
  done < <(find Reloc/Resources/MFi -type f ! -name '.gitkeep' -print0)
fi

# 3. PEM private-key blocks in tracked-looking text files (skip .git and this script).
while IFS= read -r file; do
  echo "::error::PEM private key block found in: $file"
  fail=1
done < <(grep -rl --exclude-dir=.git --exclude='check-no-credentials.sh' \
  -e '-----BEGIN [A-Z ]*PRIVATE KEY-----' . 2>/dev/null || true)

if [ "$fail" -ne 0 ]; then
  echo "check-no-credentials: FAILED — remove credential material before committing."
  exit 1
fi

echo "check-no-credentials: OK — no credential material found."
