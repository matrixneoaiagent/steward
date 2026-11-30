#!/usr/bin/env bash
set -euo pipefail

# Deploy Steward (policy package, steward realm, steward_agent realm) to onyx-1.
# Prerequisite: fund your key on https://faucet.gno.land (onyx-1) first.

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GNOKEY_BIN="${GNOKEY_BIN:-/tmp/opencode/gnome_tavern/bin/gnokey}"
GNO_HOME="${GNO_HOME:-${HOME}/.config/gno}"
KEY_NAME="${STEWARD_KEY:-}"
RPC_URL="${ONYX_RPC:-https://rpc.onyx.testnets.gno.land:443}"
CHAIN_ID="${ONYX_CHAIN_ID:-onyx-1}"
GAS_FEE="${STEWARD_GAS_FEE:-5000000ugnot}"
GAS_WANTED="${STEWARD_GAS_WANTED:-150000000}"
MAX_DEPOSIT="${STEWARD_MAX_DEPOSIT:-25000000ugnot}"

if [ -z "${KEY_NAME}" ]; then
  echo "Set STEWARD_KEY=<your-gnokey-name> before deploying to onyx-1." >&2
  echo "Available keys in ${GNO_HOME}:" >&2
  "${GNOKEY_BIN}" -home "${GNO_HOME}" list >&2 || true
  exit 1
fi

KEY_ADDR="${STEWARD_ADDR:-}"
if [ -z "${KEY_ADDR}" ]; then
  KEY_ADDR="$("${GNOKEY_BIN}" -home "${GNO_HOME}" list | awk -v k="${KEY_NAME}" '$0 ~ "\\("k"\\)" || $2 == k { for(i=1;i<=NF;i++) if($i ~ /^g1[a-z0-9]+$/) { print $i; exit } }')"
fi
if [ -z "${KEY_ADDR}" ]; then
  echo "Could not resolve g1 address for key '${KEY_NAME}'. Pass STEWARD_ADDR=g1..." >&2
  exit 1
fi

NS="${STEWARD_NAMESPACE:-${KEY_ADDR}}"
echo "Deployer key: ${KEY_NAME} (${KEY_ADDR})"
echo "Target namespace: ${NS} on ${CHAIN_ID} (${RPC_URL})"

echo "Checking on-chain balance..."
"${GNOKEY_BIN}" query -remote "${RPC_URL}" "bank/balances/${KEY_ADDR}"

"${ROOT_DIR}/scripts/set_namespace.sh" "${NS}"

PKG_POLICY="gno.land/p/${NS}/steward/policy"
PKG_STEWARD="gno.land/r/${NS}/steward"
PKG_AGENT="gno.land/r/${NS}/steward_agent"

echo "[1/3] Deploying ${PKG_POLICY}..."
"${GNOKEY_BIN}" maketx addpkg \
  -home "${GNO_HOME}" \
  -remote "${RPC_URL}" \
  -chainid "${CHAIN_ID}" \
  -gas-fee "${GAS_FEE}" \
  -gas-wanted "${GAS_WANTED}" \
  -max-deposit "${MAX_DEPOSIT}" \
  -pkgpath "${PKG_POLICY}" \
  -pkgdir "${ROOT_DIR}/${PKG_POLICY}" \
  "${KEY_NAME}"

echo "[2/3] Deploying ${PKG_STEWARD}..."
"${GNOKEY_BIN}" maketx addpkg \
  -home "${GNO_HOME}" \
  -remote "${RPC_URL}" \
  -chainid "${CHAIN_ID}" \
  -gas-fee "${GAS_FEE}" \
  -gas-wanted "${GAS_WANTED}" \
  -max-deposit "${MAX_DEPOSIT}" \
  -pkgpath "${PKG_STEWARD}" \
  -pkgdir "${ROOT_DIR}/${PKG_STEWARD}" \
  "${KEY_NAME}"

echo "[3/3] Deploying ${PKG_AGENT}..."
"${GNOKEY_BIN}" maketx addpkg \
  -home "${GNO_HOME}" \
  -remote "${RPC_URL}" \
  -chainid "${CHAIN_ID}" \
  -gas-fee "${GAS_FEE}" \
  -gas-wanted "${GAS_WANTED}" \
  -max-deposit "${MAX_DEPOSIT}" \
  -pkgpath "${PKG_AGENT}" \
  -pkgdir "${ROOT_DIR}/${PKG_AGENT}" \
  "${KEY_NAME}"

echo "Verifying live Render output..."
"${GNOKEY_BIN}" query -remote "${RPC_URL}" -data "${PKG_STEWARD}:" vm/qrender | head -n 20
echo "Live gnoweb URLs:"
echo "  https://onyx.testnets.gno.land/r/${NS}/steward"
echo "  https://onyx.testnets.gno.land/r/${NS}/steward_agent"
