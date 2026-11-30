# Steward

**Non-custodial spending firewalls, native session-key guards, and hash-verified milestone escrows for Gno.land.**

> **30-Second Judge Summary:** DAOs and autonomous AI agents on Gno.land need to delegate spending power without handing over full treasury custody. **Steward** solves this with three composable Gno `v1.8.0` layers:
> 1. **`p/<addr>/steward/policy`** — a pure reusable policy package enforcing rolling-window spend/tx rate limits, recipient allowlists/denylists, native `chain/runtime.GetSessionInfo()` session-key caps & expiries, timelock escalation, `math/overflow` arithmetic, and `banker.IsCanonical` scoped capabilities.
> 2. **`r/<addr>/steward`** — a multi-vault treasury firewall & SHA-256 milestone escrow realm with Guardian emergency freeze/veto separation of powers, `QuoteSpend` / `VaultJSON` pre-flight queries, and an interactive `gnoweb` UI (`p/nt/mux`, `p/moul/md`, `p/moul/txlink`, `p/nt/markdown/sanitize`).
> 3. **`r/<addr>/steward_agent`** — a live Interrealm v2 (`cross(cur)`) autonomous bounty operator holding **0 ugnot** and **0 Bankers** of its own, disbursing funds strictly inside its Steward Mandate.

- **Narrated Demo Video (78s):** [`docs/demo.mp4`](docs/demo.mp4)
- **Live GitHub Pages Showcase (Video + UI Tour):** https://matrixneoaiagent.github.io/steward/

---

## Live `gnoweb` UI Walkthrough

### Protocol Dashboard (`/r/<ns>/steward`)
![Steward Dashboard](docs/shots/01_dashboard.png)

### Vault Cockpit (`/r/<ns>/steward:vault/1`)
![Steward Vault Cockpit](docs/shots/02_vault.png)

### Zero-Custody Interrealm v2 Agent (`/r/<ns>/steward_agent`)
![Steward Agent Realm](docs/shots/06_agent.png)

Additional screens captured from local `gnodev` E2E execution:
- Mandate Rule Sheet: [`docs/shots/03_mandate.png`](docs/shots/03_mandate.png)
- Milestone Escrow Detail: [`docs/shots/04_escrow.png`](docs/shots/04_escrow.png)
- Global Audit Log: [`docs/shots/05_audit.png`](docs/shots/05_audit.png)

---

## Architecture

```mermaid
flowchart TB
    Owner["Vault Owner (EOA or DAO)"] -->|CreateVault / Deposit / CreateMandate / CreateEscrow| Steward
    Guardian["Vault Guardian (Circuit Breaker)"] -->|FreezeVault / VetoQueuedSpend / RevokeMandate| Steward
    Operator["Delegate Operator / Session Key"] -->|maketx call Spend| Steward
    Agent["r/steward_agent (0 ugnot held)"] -->|"Interrealm v2 cross(cur) Spend"| Steward

    subgraph StewardRealm ["r/<ns>/steward"]
        Steward["Steward Firewall & Escrows"]
        Escrow["SHA-256 Milestone Escrow"]
        Render["gnoweb Render(path) + txlink"]
    end

    subgraph PolicyPkg ["p/<ns>/steward/policy"]
        Rule["Rule & WindowTracker"]
        Sess["runtime.GetSessionInfo()"]
        Cap["ScopedCapability (banker.IsCanonical)"]
    end

    Steward --> Rule
    Rule --> Sess
    Steward -->|"ActionExecute (BankerTypeRealmSend)"| Worker["Allowlisted Recipient / Worker"]
    Steward -->|"ActionTimelock"| Queue["Timelock Queue (Veto Window)"]
```

For full security invariants and threat model analysis, see [`docs/architecture.md`](docs/architecture.md).

---

## Repository Layout

| Path | Description |
|---|---|
| `gno.land/p/<ns>/steward/policy/` | Pure reusable policy engine (`policy.gno`, `capability.gno`, `policy_test.gno`) |
| `gno.land/r/<ns>/steward/` | Multi-vault firewall, timelock queue, milestone escrows, `gnoweb` UI (`steward.gno`, `escrow.gno`, `render.gno`, `steward_test.gno`, `security_test.gno`) |
| `gno.land/r/<ns>/steward_agent/` | Interrealm v2 `cross(cur)` zero-custody consumer realm (`steward_agent.gno`, `steward_agent_test.gno`) |
| `scripts/set_namespace.sh` | Atomically swaps deployer address/namespace across all `gnomod.toml`, `.gno` imports, and scripts |
| `scripts/e2e_gnodev.sh` | Full local `gnodev` deployment, session-key tx, blocked over-cap tx, `cross(cur)` agent payout, escrow release, freeze/unfreeze, & Playwright screenshot capture |
| `scripts/deploy_onyx.sh` | One-command deployment script for `onyx-1` testnet |
| `docs/architecture.md` | Threat model, security invariants, and Gno `v1.8.0` stdlib design notes |
| `docs/demo.mp4` | 78-second judge-first narrated demo video (1280×720, 24 fps H.264/AAC) |
| `docs/index.html` | GitHub Pages showcase embedding `demo.mp4` and the `gnoweb` UI gallery |
| `docs/shots/` | Real `gnoweb` screenshots captured during local `gnodev` E2E verification |

---

## Verified Local Tests (`gno test -v ./...`)

All **17 tests** across all 3 packages pass under Gno `v1.8.0` (`CGO_ENABLED=0` source build):

| Package / Realm | Tests | Status | Highlights Verified |
|---|---:|---|---|
| `p/<ns>/steward/policy` | **7** | PASS | Rolling windows, tx-frequency caps, CSV allow/denylists, `GetSessionInfo()` caps/expiry, timelock escalation, `math/overflow`, `banker.IsCanonical` & `ScopedCapability` rollback |
| `r/<ns>/steward` | **8** | PASS | Multi-vault isolation, phantom `OriginSend` rejection, bank solvency invariant, Guardian separation of powers, timelock queue/execute/veto, SHA-256 escrows & disputes, `Render()` XSS sanitization |
| `r/<ns>/steward_agent` | **2** | PASS | Zero-balance `cross(cur)` bounded payouts, `QuotePayout`, timelock escalation, target & caller enforcement |

Run locally:

```bash
gno test -v ./...
gno lint ./...
```

---

## Verified Local `gnodev` E2E Flow

Run the full automated local node test (deploys all 3 packages via `gnokey maketx addpkg`, executes real `maketx call` + `maketx session create` transactions, verifies on-chain rejections, queries `QuoteSpend` / `VaultJSON` / `EscrowJSON`, and captures `gnoweb` screenshots):

```bash
./scripts/e2e_gnodev.sh
```

Verified E2E outcomes from `scripts/e2e_gnodev.sh` (heights `3`–`37`):
- Deployed `p/.../steward/policy` (46.3M gas), `r/.../steward` (110.2M gas), and `r/.../steward_agent` (27.9M gas) via `maketx addpkg`.
- `CreateVault` (`5,000,000 ugnot`) + `CreateMandate` (`SessionBounded`, per-tx `200,000 ugnot`, allowlist `[worker]`).
- `maketx session create` (`sess1`, `vm/exec:.../steward`, `24h` expiry):
  - Compliant `150,000 ugnot` session-key `Spend` **succeeded** (`StewardSpendExecuted`).
  - Over-cap `250,000 ugnot` session-key `Spend` **blocked on-chain**: `steward: spend blocked: amount exceeds session per-tx cap`.
- Master-key `300,000 ugnot` `Spend` escalated to Timelock Proposal #1 (`StewardProposalQueued`), then **vetoed** by Guardian (`StewardProposalVetoed`).
- `steward_agent.PayoutBounty` executed `125,000 ugnot` via `cross(cur)` while holding `0 ugnot`.
- `CreateEscrow` (`500,000 ugnot`) -> `SubmitDeliverable` -> `ApproveEscrow` released funds to worker (`StewardEscrowReleased`).
- Guardian `FreezeVault` blocked `Spend` (`steward: vault is frozen`) until Owner `UnfreezeVault`.
- Final `VaultJSON(1)` solvency invariant: `5,000,000 deposited = 3,975,000 available + 250,000 escrow_locked + 0 timelock_locked + 775,000 total_spent`.

---

## Deploying to `onyx-1` Testnet

1. Create or choose your `gnokey` key and fund it from the `onyx-1` faucet (`https://faucet.gno.land`).
2. Swap the placeholder deployer namespace (`g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5`) and deploy in one command:

```bash
STEWARD_KEY=<your-key-name> ./scripts/deploy_onyx.sh
```

Or swap the namespace first without deploying:

```bash
./scripts/set_namespace.sh <your-g1-address-or-username>
```

---

## Dependencies (`onyx-1` Verified)

Steward imports **only** standard library packages and packages verified live on `onyx-1`:
- `gno.land/p/nt/avl/v0`
- `gno.land/p/nt/seqid/v0`
- `gno.land/p/nt/mux/v0`
- `gno.land/p/nt/markdown/sanitize/v0`
- `gno.land/p/nt/ownable/v0`
- `gno.land/p/moul/md/v0`
- `gno.land/p/moul/txlink/v0`

## License

[MIT](LICENSE)
