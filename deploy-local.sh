#!/usr/bin/env bash
# Deploy this working tree to Home Assistant as a locally managed custom
# component. HACS no longer owns /config/custom_components/mail_and_packages,
# so updates are deliberate: rebase this branch onto a newer upstream tag,
# re-run the tests, then run this script again.
#
#   ./deploy-local.sh            # deploy
#   ./deploy-local.sh --dry-run  # show what would change
set -euo pipefail

HA_HOST="${HA_HOST:-ha}"
REMOTE_DIR=/config/custom_components/mail_and_packages
SRC="$(cd "$(dirname "$0")" && pwd)/custom_components/mail_and_packages"

# Upstream's release workflow rewrites the "0.0.0-dev" placeholder at publish
# time. Nothing does that for us, so stamp it here from the base tag plus the
# number of local commits, e.g. 0.5.21+local.3.
BASE_TAG="$(git -C "$(dirname "$SRC")/.." describe --tags --abbrev=0 --match '[0-9]*' HEAD)"
LOCAL_COMMITS="$(git -C "$(dirname "$SRC")/.." rev-list --count "${BASE_TAG}..HEAD")"
VERSION="${BASE_TAG}+local.${LOCAL_COMMITS}"

if [ -n "$(git -C "$(dirname "$SRC")/.." status --porcelain)" ]; then
  echo "WARNING: working tree is dirty; deploying uncommitted changes." >&2
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$SRC" "$STAGE/mail_and_packages"
find "$STAGE" -name '__pycache__' -type d -prune -exec rm -rf {} +

python3 - "$STAGE/mail_and_packages" "$VERSION" <<'PY'
import json, pathlib, re, sys
root, version = pathlib.Path(sys.argv[1]), sys.argv[2]
m = root / "manifest.json"
data = json.loads(m.read_text())
data["version"] = version
m.write_text(json.dumps(data, indent=2) + "\n")
c = root / "const.py"
text, n = re.subn(r'^VERSION = ".*"', f'VERSION = "{version}"', c.read_text(), count=1, flags=re.M)
assert n == 1, "VERSION line not found in const.py"
c.write_text(text)
print(f"stamped version {version}")
PY

RSYNC_FLAGS=(-a --delete --exclude='__pycache__' --exclude='images/')
if [ "${1:-}" = "--dry-run" ]; then
  RSYNC_FLAGS+=(--dry-run --itemize-changes)
fi

# /config is root-owned and the login user is unprivileged, so land the tree in
# a temp dir first and move it into place with sudo.
rsync "${RSYNC_FLAGS[@]}" -e ssh "$STAGE/mail_and_packages/" "${HA_HOST}:/tmp/mp-deploy/"
if [ "${1:-}" = "--dry-run" ]; then
  echo "dry run: nothing installed"
  exit 0
fi

ssh "$HA_HOST" "sudo rsync -a --delete --exclude='images/' /tmp/mp-deploy/ ${REMOTE_DIR}/ && rm -rf /tmp/mp-deploy"
echo "deployed ${VERSION} to ${HA_HOST}:${REMOTE_DIR}"
echo "restart Home Assistant to load it"
