#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 1 ]; then
  echo "Usage: $0 <new-g1-address-or-username>" >&2
  echo "Example: $0 g1youraddresshere..." >&2
  exit 1
fi

NEW_NS="$1"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Detect current namespace directory under gno.land/r/
CURRENT_NS="$(basename "$(find "${ROOT_DIR}/gno.land/r" -mindepth 1 -maxdepth 1 -type d | head -n 1)")"
if [ -z "${CURRENT_NS}" ]; then
  echo "Could not detect current namespace under ${ROOT_DIR}/gno.land/r" >&2
  exit 1
fi

if [ "${CURRENT_NS}" = "${NEW_NS}" ]; then
  echo "Namespace is already ${NEW_NS}"
  exit 0
fi

echo "Swapping Steward namespace: ${CURRENT_NS} -> ${NEW_NS}"

mv "${ROOT_DIR}/gno.land/p/${CURRENT_NS}" "${ROOT_DIR}/gno.land/p/${NEW_NS}"
mv "${ROOT_DIR}/gno.land/r/${CURRENT_NS}" "${ROOT_DIR}/gno.land/r/${NEW_NS}"

# Update package/realm paths, defaultAdmin, and script NS variables without
# touching unrelated test fixture addresses.
while IFS= read -r -d '' f; do
  sed -i \
    -e "s|gno\\.land/p/${CURRENT_NS}/|gno.land/p/${NEW_NS}/|g" \
    -e "s|gno\\.land/r/${CURRENT_NS}/|gno.land/r/${NEW_NS}/|g" \
    -e "s|/r/${CURRENT_NS}/|/r/${NEW_NS}/|g" \
    -e "s|/p/${CURRENT_NS}/|/p/${NEW_NS}/|g" \
    -e "s|defaultAdmin *= *address(\"${CURRENT_NS}\")|defaultAdmin    = address(\"${NEW_NS}\")|g" \
    -e "s|NS=\"${CURRENT_NS}\"|NS=\"${NEW_NS}\"|g" \
    "$f"
done < <(find "${ROOT_DIR}" \
  -path "${ROOT_DIR}/docs/shots" -prune -o \
  -type f \( -name "gnomod.toml" -o -name "*.gno" -o -name "*.sh" -o -name "*.md" \) -print0)

echo "Updated namespace to ${NEW_NS}. Verifying with gno test..."
GNO_BIN="${GNO_BIN:-/tmp/opencode/gnome_tavern/bin/gno}"
if [ -x "${GNO_BIN}" ]; then
  "${GNO_BIN}" test -C "${ROOT_DIR}" ./...
fi
