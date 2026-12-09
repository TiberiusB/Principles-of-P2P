#!/usr/bin/env bash
# Upgrade @arabold/docs-mcp-server and restart grounded-docs.
# Usage: bash upgrade-docs-mcp-server.sh [version]
# Example: bash upgrade-docs-mcp-server.sh 3.5.0
set -euo pipefail

VERSION="${1:-3.5.0}"
export PATH="${HOME}/.local/opt/node-22/bin:${PATH}"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=${XDG_RUNTIME_DIR}/bus}"

echo "==> Node $(node -v) (need >= 22.14 for docs-mcp-server >= 3.5.0)"
node -e '
const [maj,min]=process.versions.node.split(".").map(Number);
if (maj<22 || (maj===22 && min<14)) {
  console.error("Node 22.14+ required");
  process.exit(1);
}'

echo "==> Stopping grounded-docs"
systemctl --user stop grounded-docs.service || true

echo "==> Installing @arabold/docs-mcp-server@${VERSION}"
npm install -g "@arabold/docs-mcp-server@${VERSION}"
ln -sfn "$(command -v docs-mcp-server)" "${HOME}/.local/bin/docs-mcp-server"

INSTALLED="$(docs-mcp-server --version)"
echo "==> Installed version: ${INSTALLED}"
if [[ "${INSTALLED}" != "${VERSION}" ]]; then
  echo "WARNING: expected ${VERSION}, got ${INSTALLED}" >&2
fi

echo "==> Confirming embedding config (nomic / no telemetry)"
docs-mcp-server config set app.embeddingModel openai:nomic-embed-text
docs-mcp-server config set app.telemetryEnabled false

echo "==> Starting grounded-docs"
systemctl --user daemon-reload
systemctl --user start grounded-docs.service
sleep 3
systemctl --user --no-pager --lines=15 status grounded-docs.service || true

for i in $(seq 1 40); do
  code="$(curl -sS -o /dev/null -w '%{http_code}' http://127.0.0.1:6280/ || echo 000)"
  if [[ "${code}" == "200" ]]; then
    echo "==> UI http://127.0.0.1:6280/ -> ${code}"
    break
  fi
  sleep 1
done

echo "==> Libraries (head):"
docs-mcp-server list 2>&1 | head -40 || true
echo
echo "Done. Reload MCP in Cursor Settings → MCP."
echo "Release notes: https://github.com/arabold/docs-mcp-server/releases/tag/v${VERSION}"
