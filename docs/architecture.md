# Steward Architecture & Security Invariants

## 1. Design Philosophy

Steward separates **custody**, **policy evaluation**, **emergency intervention**, and **execution** across distinct roles and Gno `v1.8.0` primitives:

1. **Owner** (`p/nt/ownable/v0`): creates vaults, sets mandates, approves milestone escrows, withdraws available funds, and clears emergency freezes.
2. **Guardian**: emergency circuit breaker only. Can `FreezeVault`, `VetoQueuedSpend`, and `RevokeMandate`. **Cannot** unfreeze, withdraw, or redirect funds.
3. **Delegate** (EOA, session key, or autonomous realm): calls `Spend` within strict `policy.Rule` limits.
4. **Worker / Arbiter**: Milestone Escrow counterparties with SHA-256 spec/proof hash commitments.

## 2. Gno `v1.8.0` Primitives Leveraged

| Primitive | How Steward Uses It |
|---|---|
| `chain/runtime.GetSessionInfo()` | Inspects `isSession`, `pubKeyAddr`, and `expiresAt` on every `Spend` / `QuoteSpend` / `ScopedCapability.Send`, enforcing `SessionForbidden`, `SessionBounded` (mandatory non-zero expiry + per-tx + cumulative per-session-key caps), and `SessionAny`. |
| `chain/banker.IsCanonical(b)` | `policy.AssertCanonicalBanker` and `policy.NewScopedCapability` reject mock/no-op `Banker` structs before any state mutation. |
| `math/overflow` (`Add64`, `Sub64`, `Add64p`, `Sub64p`) | Every balance, rolling-window total, tx counter, and session spend update uses checked arithmetic so `math.MaxInt64` wraparound attacks fail closed. |
| `cur.Previous().IsUserCall()` + `BankerTypeOriginSend` + Solvency Check | Defends `CreateVault` and `Deposit` against `maketx run` / intermediary realm phantom `OriginSend()` spoofing: requires direct EOA call (`IsUserCall()`), accepts only `ugnot`, and verifies physical realm `GetCoin` >= `totalTrackedUgnot + deposit`. |
| Interrealm v2 `cross(cur)` | `steward_agent` holds 0 coins and 0 `Banker` handles; crossing into `steward.Spend(cross(cur), ...)` attributes `cur.Previous().Address()` to `steward_agent`'s package address. |
| `p/nt/markdown/sanitize/v0` + `p/moul/md/v0` | All user-supplied strings (`label`, `title`, `memo`, `reason`, `artifactURI`, addresses) are escaped for their exact Markdown/GFM slot (`TableCell`, `InlineText`, `InlineCode`, `Blockquote`, `URL`). |

## 3. Solvency & Isolation Invariants

For every vault $v$:
$$v.\text{TotalDeposited} = v.\text{Available} + v.\text{EscrowLocked} + v.\text{TimelockLocked} + v.\text{TotalSpent}$$

Globally across the `steward` realm:
$$\text{BankBalance}(\text{steward}, \text{ugnot}) \ge \text{totalTrackedUgnot} = \sum_{v} \left(v.\text{Available} + v.\text{EscrowLocked} + v.\text{TimelockLocked}\right)$$

Every outbound transfer follows strict **Checks-Effects-Interactions (CEI)**:
1. Validate caller, vault freeze state, mandate revocation, rule bounds, and available balance.
2. Mutate vault balances, tracker counters, and proposal/escrow status **before** calling `banker.NewBanker(banker.BankerTypeRealmSend, cur).SendCoins(...)`.
3. Inside `ScopedCapability.Send`, snapshot `WindowTracker` before `SendCoins` and restore on `recover()` so failed bank transfers cannot burn rolling-window allowance.
