#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN_DIR="${BIN_DIR:-/tmp/opencode/gnome_tavern/bin}"
GNOKEY="${BIN_DIR}/gnokey"
GNODEV="${BIN_DIR}/gnodev"
PY_PW="${PY_PW:-/home/kozak/mllm/venv/bin/python}"

NS="g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5"
PKG_POLICY="gno.land/p/${NS}/steward/policy"
PKG_STEWARD="gno.land/r/${NS}/steward"
PKG_AGENT="gno.land/r/${NS}/steward_agent"

WORK="/tmp/opencode/steward-e2e"
GNO_HOME="${WORK}/home"
SESS_HOME="${WORK}/sess-home"
NODE_DIR="${WORK}/node"
LOG_FILE="${WORK}/gnodev.log"
RPC="127.0.0.1:26657"
WEB="http://127.0.0.1:8888"

rm -rf "${WORK}"
mkdir -p "${GNO_HOME}" "${SESS_HOME}" "${NODE_DIR}"

GNODEV_PID=""
cleanup() {
  if [ -n "${GNODEV_PID}" ] && kill -0 "${GNODEV_PID}" 2>/dev/null; then
    echo "Shutting down gnodev (pid=${GNODEV_PID})..."
    kill "${GNODEV_PID}" 2>/dev/null || true
    wait "${GNODEV_PID}" 2>/dev/null || true
  fi
}
trap cleanup EXIT

add_ephemeral_key() {
  local home="$1"
  local name="$2"
  printf "\n\n" | "${GNOKEY}" -home "${home}" add "${name}" -insecure-password-stdin >/dev/null 2>&1
}

get_addr() {
  local home="$1"
  local name="$2"
  local out
  out="$("${GNOKEY}" -home "${home}" list)"
  printf "%s\n" "${out}" | awk -v k="${name}" '$0 ~ "\\("k"\\)" || $2 == k { for(i=1;i<=NF;i++) if($i ~ /^g1[a-z0-9]+$/) { print $i; exit } }'
}

get_pub() {
  local home="$1"
  local name="$2"
  local out
  out="$("${GNOKEY}" -home "${home}" list)"
  printf "%s\n" "${out}" | awk -v k="${name}" '$0 ~ "\\("k"\\)" || $2 == k { for(i=1;i<=NF;i++) if($i ~ /^gpub1[a-z0-9]+/) { gsub(/,/, "", $i); print $i; exit } }'
}

echo "=== 1. Creating isolated ephemeral test keys in ${GNO_HOME} (and ${SESS_HOME} for session key) ==="
printf "source bonus chronic canvas draft south burst lottery vacant surface solve popular case indicate oppose farm nothing bullet exhibit title speed wink action roast\n\n\n" | \
  "${GNOKEY}" -home "${GNO_HOME}" add test1 -recover -insecure-password-stdin >/dev/null 2>&1
add_ephemeral_key "${GNO_HOME}" guardian
add_ephemeral_key "${GNO_HOME}" operator
add_ephemeral_key "${GNO_HOME}" worker
add_ephemeral_key "${GNO_HOME}" arbiter
add_ephemeral_key "${SESS_HOME}" sess1

ADDR_TEST1="$(get_addr "${GNO_HOME}" test1)"
ADDR_GUARD="$(get_addr "${GNO_HOME}" guardian)"
ADDR_OP="$(get_addr "${GNO_HOME}" operator)"
ADDR_WORKER="$(get_addr "${GNO_HOME}" worker)"
ADDR_ARBITER="$(get_addr "${GNO_HOME}" arbiter)"
ADDR_SESS1="$(get_addr "${SESS_HOME}" sess1)"
PUB_SESS1="$(get_pub "${SESS_HOME}" sess1)"

echo "test1:    ${ADDR_TEST1}"
echo "guardian: ${ADDR_GUARD}"
echo "operator: ${ADDR_OP}"
echo "worker:   ${ADDR_WORKER}"
echo "arbiter:  ${ADDR_ARBITER}"
echo "sess1:    ${ADDR_SESS1}"

echo "=== 2. Starting local gnodev node ==="
(
  cd "${NODE_DIR}" && exec "${GNODEV}" local \
    -home "${GNO_HOME}" \
    -no-watch \
    -empty-blocks=false \
    -add-account "${ADDR_GUARD}=1000000000ugnot" \
    -add-account "${ADDR_OP}=1000000000ugnot" \
    -add-account "${ADDR_WORKER}=1000000000ugnot" \
    -add-account "${ADDR_ARBITER}=1000000000ugnot" \
    -paths "gno.land/p/nt/avl/v0,gno.land/p/nt/seqid/v0,gno.land/p/nt/mux/v0,gno.land/p/nt/markdown/sanitize/v0,gno.land/p/nt/ownable/v0,gno.land/p/moul/md/v0,gno.land/p/moul/txlink/v0" \
    >"${LOG_FILE}" 2>&1
) &
GNODEV_PID=$!

for i in $(seq 1 40); do
  if curl -sf "http://${RPC}/status" >/dev/null 2>&1 && curl -sf "${WEB}/" >/dev/null 2>&1; then
    break
  fi
  sleep 0.5
done
curl -sf "http://${RPC}/status" >/dev/null
echo "gnodev RPC + gnoweb ready (pid=${GNODEV_PID})."

tx_call() {
  local signer="$1"
  local pkg="$2"
  local fn="$3"
  local send="$4"
  shift 4
  local args_flags=()
  for a in "$@"; do
    args_flags+=(-args "${a}")
  done
  local send_flag=()
  if [ -n "${send}" ]; then
    send_flag=(-send "${send}")
  fi
  printf "\n" | "${GNOKEY}" maketx call \
    -home "${GNO_HOME}" \
    -remote "${RPC}" \
    -chainid dev \
    -gas-fee 1000000ugnot \
    -gas-wanted 25000000 \
    -insecure-password-stdin \
    -pkgpath "${pkg}" \
    -func "${fn}" \
    "${send_flag[@]}" \
    "${args_flags[@]}" \
    "${signer}"
  local rc=$?
  sleep 1
  return "${rc}"
}

echo "=== 3. Deploying p/steward/policy, r/steward, r/steward_agent via maketx addpkg ==="
for pkg in "${PKG_POLICY}" "${PKG_STEWARD}" "${PKG_AGENT}"; do
  echo "Deploying ${pkg}..."
  printf "\n" | "${GNOKEY}" maketx addpkg \
    -home "${GNO_HOME}" \
    -remote "${RPC}" \
    -chainid dev \
    -gas-fee 5000000ugnot \
    -gas-wanted 150000000 \
    -max-deposit 25000000ugnot \
    -insecure-password-stdin \
    -pkgpath "${pkg}" \
    -pkgdir "${ROOT_DIR}/${pkg}" \
    test1
  sleep 1.5
done

echo "=== 4. Running E2E Vault, Mandate, Session-Key, Timelock, Escrow & Agent Flows ==="

echo "[Step A] CreateVault (#1) with 5,000,000 ugnot"
tx_call test1 "${PKG_STEWARD}" CreateVault "5000000ugnot" "DAO Ops Treasury" "${ADDR_GUARD}" "5"

echo "[Step B] CreateMandate (#1) for operator (SessionBounded, allowlist=worker)"
tx_call test1 "${PKG_STEWARD}" CreateMandate "" \
  "1" "${ADDR_OP}" "Operator Session Mandate" \
  "400000" "1000000" "20" "5" "250000" "0" \
  "1" "${ADDR_WORKER}" "" \
  "1" "200000" "350000"

echo "[Step C] QuoteSpend pre-flight query (vm/qeval)"
"${GNOKEY}" query -remote "${RPC}" -data "${PKG_STEWARD}.QuoteSpend(1, 1, \"${ADDR_OP}\", \"${ADDR_WORKER}\", 150000)" vm/qeval

echo "[Step D] Create native Gno session account sess1 for operator"
printf "\n" | "${GNOKEY}" maketx session create \
  -home "${GNO_HOME}" \
  -remote "${RPC}" \
  -chainid dev \
  -gas-fee 1000000ugnot \
  -gas-wanted 15000000 \
  -insecure-password-stdin \
  -pubkey "${PUB_SESS1}" \
  -allow-paths "vm/exec:${PKG_STEWARD}" \
  -spend-limit "10000000ugnot" \
  -expires-at "24h" \
  operator
sleep 1.2

echo "[Step E] Session-key Spend (150,000 ugnot <= 200,000 session cap)"
printf "\n" | "${GNOKEY}" maketx call \
  -home "${SESS_HOME}" \
  -remote "${RPC}" \
  -chainid dev \
  -gas-fee 1000000ugnot \
  -gas-wanted 25000000 \
  -insecure-password-stdin \
  -master "${ADDR_OP}" \
  -pkgpath "${PKG_STEWARD}" \
  -func Spend \
  -args "1" -args "1" -args "${ADDR_WORKER}" -args "150000" -args "Session-key payout #1" \
  sess1
sleep 1.2

echo "[Step F] Blocked over-cap session-key Spend (250,000 > 200,000 session cap)"
set +e
BLOCKED_OUT="$(printf "\n" | "${GNOKEY}" maketx call \
  -home "${SESS_HOME}" \
  -remote "${RPC}" \
  -chainid dev \
  -gas-fee 1000000ugnot \
  -gas-wanted 25000000 \
  -insecure-password-stdin \
  -master "${ADDR_OP}" \
  -pkgpath "${PKG_STEWARD}" \
  -func Spend \
  -args "1" -args "1" -args "${ADDR_WORKER}" -args "250000" -args "Over-cap spend" \
  sess1 2>&1)"
RC=$?
set -e
echo "Blocked spend exit=${RC}: ${BLOCKED_OUT}"
if [ "${RC}" -eq 0 ] || ! printf "%s" "${BLOCKED_OUT}" | grep -q "exceeds session per-tx cap"; then
  echo "ERROR: expected over-cap session spend to be rejected!" >&2
  exit 1
fi

echo "[Step G] Master-key Spend above timelock threshold (300,000 > 250,000) -> Queues Proposal #1"
tx_call operator "${PKG_STEWARD}" Spend "" "1" "1" "${ADDR_WORKER}" "300000" "Large grant queued for timelock"

echo "[Step H] Guardian vetoes Proposal #1"
tx_call guardian "${PKG_STEWARD}" VetoQueuedSpend "" "1" "Invoice pending verification"

echo "[Step I] Interrealm v2 steward_agent cross(cur) payout"
AGENT_ADDR="$("${GNOKEY}" query -remote "${RPC}" -data "${PKG_AGENT}.AgentAddress()" vm/qeval | sed -n 's/.*"\(g1[a-z0-9]*\)".*/\1/p' | head -n 1)"
echo "Resolved steward_agent realm address: ${AGENT_ADDR}"
tx_call test1 "${PKG_STEWARD}" CreateMandate "" \
  "1" "${AGENT_ADDR}" "Autonomous Agent Mandate" \
  "300000" "600000" "20" "5" "0" "0" \
  "1" "${ADDR_WORKER}" "" \
  "0" "0" "0"
tx_call test1 "${PKG_AGENT}" Configure "" "1" "2"
tx_call test1 "${PKG_AGENT}" PayoutBounty "" "${ADDR_WORKER}" "125000" "Bounty #42 via cross(cur)"

echo "[Step J] Milestone Escrow lifecycle (Create -> SubmitDeliverable -> ApproveEscrow)"
SPEC_HASH="e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
tx_call test1 "${PKG_STEWARD}" CreateEscrow "" "1" "${ADDR_WORKER}" "${ADDR_ARBITER}" "500000" "${SPEC_HASH}" "999999" "Policy Audit Milestone"
tx_call worker "${PKG_STEWARD}" SubmitDeliverable "" "1" "${SPEC_HASH}" "https://github.com/steward-gno/steward"
tx_call test1 "${PKG_STEWARD}" ApproveEscrow "" "1"

echo "[Step K] Escrow #2 + Guardian FreezeVault -> Blocked Spend -> Owner UnfreezeVault"
tx_call test1 "${PKG_STEWARD}" CreateEscrow "" "1" "${ADDR_WORKER}" "${ADDR_ARBITER}" "250000" "deadbeef1234567890" "999999" "Mainnet Indexer Milestone"
tx_call guardian "${PKG_STEWARD}" FreezeVault "" "1"
set +e
FROZEN_OUT="$(tx_call operator "${PKG_STEWARD}" Spend "" "1" "1" "${ADDR_WORKER}" "50000" "Should fail while frozen" 2>&1)"
FRC=$?
set -e
echo "Frozen spend exit=${FRC}: ${FROZEN_OUT}"
if [ "${FRC}" -eq 0 ] || ! printf "%s" "${FROZEN_OUT}" | grep -q "vault is frozen"; then
  echo "ERROR: expected spend on frozen vault to fail!" >&2
  exit 1
fi
tx_call test1 "${PKG_STEWARD}" UnfreezeVault "" "1"

echo "[Step L] Querying VaultJSON + EscrowJSON + capturing gnoweb screenshots"
"${GNOKEY}" query -remote "${RPC}" -data "${PKG_STEWARD}.VaultJSON(1)" vm/qeval
"${GNOKEY}" query -remote "${RPC}" -data "${PKG_STEWARD}.EscrowJSON(1)" vm/qeval

PLAYWRIGHT_NODEJS_PATH="${PLAYWRIGHT_NODEJS_PATH:-/home/kozak/.local/bin/node}" \
  "${PY_PW}" "${ROOT_DIR}/scripts/capture_shots.py" "${WEB}" "${NS}" "${ROOT_DIR}/docs/shots"

echo "=== E2E gnodev verification COMPLETE ==="
