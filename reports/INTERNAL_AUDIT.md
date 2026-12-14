# RWAmarket internal smart-contract audit

**Internal engineering review · 14 December 2026**  
**Release decision · Hold a real-funds perps launch and any transfer of production authority to the governor.**

The full Foundry project cannot compile. Independently, the trading engine can credit profitable settlements without debiting a funded counterparty, and the governor calculates vote weight from current stake. The trading engine also accepts quotes at the adapter boundary without enforcing data freshness and price validity itself. Restoring the build is the first engineering task. Trading solvency, price integrity, and governance voting integrity are separate release gates.

The vesting vault has a confirmed accounting defect that can prevent immediate access to already-vested tokens after revocation. Vesting can be evaluated as a standalone release once its fixes pass and custody and ownership are verified.

## 1. Scope and method

| Item | Audit scope |
| --- | --- |
| Source reviewed | Solidity contracts and interfaces under `src/`, Foundry tests under `test/`, `script/deploy/Deploy.s.sol`, `foundry.toml`, and the project README. |
| Snapshot | The 43 files under `src/`, `test/`, and `script/`, including `foundry.toml`, match the files used in the full-build Medusa attempt byte for byte. Aggregate SHA-256 `a77d1642b208907dfc0d9f2f14f38eecd48ff314b4d1facef56a4411778e0895`. The digest is over sorted lines containing the repository-relative path, a space, and the lowercase SHA-256 of that file, joined with LF. |
| Manual review | Traced contract roles, token custody, price inputs, position entry and exit, liability changes, governance state transitions, and deploy-time configuration. Compared code behavior against interfaces, tests, and stated product behavior. |
| Runtime evidence | Full Medusa compile attempt, two prior local Medusa campaigns against the matching sources, and existing Foundry tests compiled in an isolated workspace. |
| Scope limits | The supplied workspace did not identify deployed addresses or chain state for verification. The review covers source and local execution. Actual signer custody, deployed bytecode, market-maker obligations, relayer behavior, and front-end flows need evidence from their respective owners. |

The review used the following sequence.

1. Establish a reproducible source baseline and verify the full-build boundary.
2. Map assets, privileged roles, and obligations by module, then trace where they cross contracts.
3. Review accounting conservation, authorization, time and price boundaries, and state transitions.
4. Compare findings with the existing Foundry tests and Medusa coverage. Mark manual findings, compiled test results, and deployment assumptions separately.
5. Rank fixes by impact, define acceptance criteria, and identify which components can be released independently.

## 2. Trust and accounting model

| Module | Assets and state | Privileged authority and key invariant |
| --- | --- | --- |
| Trading, margin, RFQ, liquidation, insurance | Settlement collateral, free balances, isolated escrow, positions, market and funding parameters, and the proposed backstop. | Trading owner sets markets, RFQ adapter, funding parameters and pause state. Margin equity is owner-fed. Usable settlement assets and any explicitly approved backstop must cover recognized obligations without double-counting reserves. |
| Pricing | Source quotes, mark prices, reporter rounds, and chain feed observations. | RFQ owner and configured reporters determine upstream data. Every accepted fill or mark must satisfy the agreed policy for source, age, units, market, and availability. |
| Vesting and VAR | One ERC-20 per vault, schedule entitlements, cumulative releases, refunds, and VAR supply. | Vault owner funds and can revoke opted-in grants. Beneficiaries claim their own schedules. VAR owner manages minters and can pause token movements. Unrevoked allocations and revoked vested snapshots must remain funded after subtracting releases. |
| VLP and staking | Depositor collateral and LP shares, plus VAR principal, rewards, penalties, and boosted balances. | VLP owner sets withdrawal cooldown and supplies yield. Staking owner funds rewards and withdraws retained penalties. Liquidity and staking liabilities need reconciliation to actual token balances. |
| Governance | Proposals, historical vote entitlement, timelock operations, and authority over owned modules. | The timelock admin controls queuing and execution. A proposal must count each eligible unit of voting power once at its defined snapshot and execute only through its scheduled operation. |
| Orders, referrals, and points | Order status, referral assignments and accrued rewards, and funded point redemption. | Keepers, authorised trade infrastructure, and programme owners control their respective operations. Order status and liabilities should reflect authenticated activity and confirmed settlement. |

## 3. Findings register

**Release blocker** marks a condition that prevents assessment or release of the stated scope. **High** affects pooled solvency, trading price integrity, or governance authority if deployed with the relevant permissions. **Medium** affects funds availability, accounting, or product behavior under meaningful conditions. **Low** denotes narrower input, lifecycle, or operational faults. All items are open in the reviewed source. Source-confirmed findings were established by inspection unless runtime evidence is explicitly stated.

| ID | Rating | Finding | Proposed owner |
| --- | --- | --- | --- |
| REL-01 | Blocker | Full build fails in three core contracts | Protocol build |
| REL-02 | Blocker | Deployment script omits the documented module and role wiring | Release engineering |
| H-01 | High | Profitable close creates an unfunded liability unless external capital is provided | Trading / risk |
| H-02 | High, conditional on assigned authority | Votes use current stake instead of proposal snapshots | Governance |
| H-03 | High | Trading price validity depends on an unverified adapter boundary | Pricing / risk |
| M-01 | Medium | Vesting revocation can delay already-vested claims | Token engineering |
| M-02 | Medium | Per-market leverage limits are stored but ignored at entry | Trading / risk |
| M-03 | Medium | Additional margin does not change the liquidation threshold | Trading / risk |
| M-04 | Medium | Funding updates the index without settling signed cash flows | Trading / risk |
| M-05 | Medium | Liquidity withdrawal cooldown is address-based while shares are transferable | Vault engineering |
| M-06 | Medium | VLP conversion can mint zero shares and disagrees with the expected share units | Vault engineering |
| M-07 | Medium | Referral attribution can be written without consent from the referee | Growth engineering |
| M-08 | Medium | Staking reward and voting reads scale with lifetime stake records | Token engineering |
| M-09 | Medium | Cross-margin, liquidation and insurance are disconnected | Trading / risk |
| L-01 | Low | Funded vesting schedules accept unsafe timing values | Token engineering |
| L-02 | Low | Order fills lack an explicit existence check and settlement binding | Trading integrations |
| L-03 | Low | Governance queue state, cancellation and call value are inconsistent | Governance |

### REL-01 · Restore the canonical contracts and build

Solidity 0.8.26 stops on parser error 7858 in incomplete-looking sources. The supplied snippets omit declarations required by their visible functions. The original workspace also lacks the dependency directory and remappings used by the isolated review. The three parser errors persisted in the full Medusa attempt after supplying OpenZeppelin Contracts 5.4.0 and forge-std 1.9.7. References include [InsuranceFund.sol:65](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/InsuranceFund.sol#L65), [PriceOracle.sol:9](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/PriceOracle.sol#L9), and [RFQAggregator.sol:83](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/RFQAggregator.sol#L83).

Restore the authoritative source for those contracts and pin dependencies and compiler settings in version control. If authoritative source is unavailable, agree on and document contract behavior before replacing a module. Release acceptance requires a clean checkout to run `forge build` and all original Foundry suites with the same dependency versions used by CI.

### REL-02 · Make the deployed topology explicit

The script deploys RFQ and the trading engine, assigns the deployer as owner, and registers demo markets. The header describes a broader system. The executable script contains no construction or role wiring for the vesting vault, VAR token, governor, timelock, insurance fund, oracle, or other described modules. A vault owner or governor authority cannot be inferred from this script. [Deploy.s.sol:9](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/script/deploy/Deploy.s.sol#L9) · [Deploy.s.sol:19](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/script/deploy/Deploy.s.sol#L19)

Define a manifest per approved deployment scope. Verify chain and collateral addresses, token and feed decimals, multisig and timelock owners, role handoffs, quote sources and freshness limits, and which modules can hold funds. Run a local or testnet deployment rehearsal and record on-chain ownership and dependency assertions. Explicitly include a supported timelock admin bootstrap if governance is enabled.

### H-01 · Fund profitable settlement before crediting it

`closePosition` converts positive realized PnL into additional withdrawable collateral. The settlement path releases the trader's escrow and adjusts ledger state without booking a matching funded debit to a counterparty, liquidity pool, or reserve. Insurance is disconnected from this path. The source therefore provides no invariant guaranteeing that each realized credit is backed. This can leave otherwise valid withdrawals competing for a shared collateral balance. The existing profitable-close test checks the returned PnL only. The fixed-quote Medusa campaign exercised zero-PnL closes. [VariationalPro.sol:121](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L121) · [VariationalPro.t.sol:64](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/test/core/VariationalPro.t.sol#L64)

**Corrective options**

- Match trades against collateralized market makers and make trader credit and counterparty debit atomic.
- Fund a designated LP settlement pool with explicit exposure limits, reserve ownership, fees and shortfall accounting. Model loss allocation and redemptions before enabling trades.
- Keep perps out of release scope until one model is implemented and verified. A profit haircut or account cap alone leaves the source of payment unspecified.

**Acceptance.** Independently reconcile withdrawable balances, open escrow, accrued revenues and other recognized obligations against actual custody throughout profitable and losing settlements, withdrawals and shortfalls. Track transfers between pools and enforce limits when new exposure is created.

### H-02 · Snapshot boosted voting power

The governor reads `staking.votingPower(voter)` when a ballot is cast. The staking value is the live total of unwithdrawn boosted stake, and the ballot guard is per address. The design does not bind counted weight to a proposal-wide historical entitlement. This becomes high impact when passed proposals control treasury, pricing, or upgrade and ownership actions. [VariationalGovernor.sol:82](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/governance/VariationalGovernor.sol#L82) · [VARStaking.sol:150](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/staking/VARStaking.sol#L150)

**Corrective options**

- Checkpoint account and total boosted balances on stake changes. Pick a stable proposal snapshot and derive vote weight and quorum from that same clock and snapshot.
- Adopt OpenZeppelin Governor and TimelockController backed by a checkpointed voting module. Use a staking-aware voting adapter if lock-tier boosts are a product requirement.
- Keep treasury and protocol authority on an explicitly scoped multisig during migration. Enable governor authority after the handoff and proposal lifecycle are verified. [OpenZeppelin governance guide](https://docs.openzeppelin.com/contracts/5.x/governance)

**Acceptance.** Voter eligibility and weight remain stable throughout a proposal, tally weight reconciles to eligible snapshot supply, and proposal queue, cancellation and execution work under the intended admin setup.

### H-03 · Validate price inputs where the engine consumes them

Opening and closing rely on RFQ quotes and direction-specific slippage limits. Liquidation relies on a raw mark price. The consumer enforces neither a positive price nor a freshness policy. The RFQ interface returns price without an observation time; the visible RFQ fragment reads stored values, can fall back to a mark, and ignores the requested size. The separate oracle draft finalizes a nonempty round and its `twap` is a sample average. The script does not wire that oracle or the Chainlink adapter into trading. The exact upstream protections remain unverified because the RFQ and oracle sources do not compile. [VariationalPro.sol:80](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L80) · [VariationalPro.sol:121](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L121) · [VariationalPro.sol:158](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L158) · [IRFQAggregator.sol:4](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/interfaces/core/IRFQAggregator.sol#L4) · [RFQAggregator.sol:24](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/RFQAggregator.sol#L24) · [PriceOracle.sol:40](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/PriceOracle.sol#L40) · [PriceOracle.sol:88](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/PriceOracle.sol#L88)

**Corrective options**

- Require authenticated, expiring market quotes with explicit size, side, units and observation time. Apply separate mark-price checks for liquidation. Define unavailable-price behavior for both risk-increasing actions and exits.
- Use supported reference feeds for marks, with per-market heartbeats and deviation limits. If deploying on an L2 with a supported sequencer uptime feed, define and enforce downtime and recovery handling. A Chainlink adapter exists but needs explicit zero/future observation-time checks and integration validation. [ChainlinkAdapter.sol:35](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/oracles/ChainlinkAdapter.sol#L35) · [Using Chainlink Data Feeds](https://docs.chain.link/data-feeds/using-data-feeds) · [Chainlink L2 sequencer feeds](https://docs.chain.link/data-feeds/l2-sequencer-feeds)
- For a reporter-based mark, set quorum, round age, membership rules and dispersion bounds. Implement an elapsed-time-weighted price if it is used as a TWAP. Gate feature availability by market and data-source readiness.

**Acceptance.** Price boundaries enforce market and unit consistency and a defined validity policy. Unavailable or stale data yields the documented action-specific response. Price acceptance, fallback, and sequencer recovery are verified through the configured adapters.

### M-01 · Preserve the vested snapshot after revocation

Revocation stores the vested snapshot in `totalAmount` and returns the unvested portion. The vested calculation still applies the time fraction to the stored snapshot. This can temporarily understate vested funds and cause the release calculation to revert when cumulative releases exceed the recalculated amount. Existing tests verify the owner refund and leave beneficiary availability after revocation unverified. [VestingVault.sol:88](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vesting/VestingVault.sol#L88) · [VestingVault.sol:105](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vesting/VestingVault.sol#L105) · [Governance.t.sol:192](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/test/governance/Governance.t.sol#L192)

**Options.** Return the stored snapshot directly for revoked schedules to preserve the current interface. If retaining the original grant on-chain is a requirement, store the original allocation and final vested entitlement as separate fields in a new deployment and expose their meanings explicitly. Validate constant post-revocation entitlement, immediate release of any unpaid vested amount, and conservation across claims and refunds.

### M-02 · Enforce the configured leverage cap

Market creation records `maxLeverage`, while position entry checks only the global `MAX_LEVERAGE`. Markets registered with lower risk limits may carry more exposure than their advertised cap. [VariationalPro.sol:80](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L80) · [VariationalPro.sol:209](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L209) · [Deploy.s.sol:29](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/script/deploy/Deploy.s.sol#L29)

Validate each market cap at configuration, then enforce both the market cap and the system cap at entry. A global-only policy is also possible if the market-specific cap is removed from the interface and product assumptions. Test market-specific boundary values and clarify treatment of existing positions when a limit changes.

### M-03 · Reconcile added margin with liquidation eligibility

Adding margin increases position margin and escrow. The liquidation-price calculation uses entry price and initial leverage and does not reference current margin. Additional collateral therefore leaves the eligibility threshold unchanged. [VariationalPro.sol:148](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L148) · [PositionMath.sol:9](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/libraries/PositionMath.sol#L9)

Derive equity and maintenance margin from current position state, in consistent units, and use the same calculation for liquidation and displayed risk. If top-ups are excluded from the product, remove that operation before launch and document the supported ways to reduce exposure. Validate long and short thresholds, collateral top-ups, funding, and maintenance-margin boundaries together.

### M-04 · Settle signed funding or remove funding from launch scope

`_settleFunding` adds an unsigned rate magnitude to the index. Positions record their entry index, but closing and liquidating do not post a funding transfer against the index difference. Funding direction and cash-flow settlement are absent from the visible implementation. [VariationalPro.sol:101](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L101) · [VariationalPro.sol:121](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L121) · [VariationalPro.sol:182](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L182)

Specify which side owes each signed rate, use signed accumulators, and post funding consistently in realized PnL, equity, and liquidation. Alternatively enforce a zero-rate product until funded cash flows are implemented. Test both signs, time boundaries and conservation between designated payers and recipients.

### M-05 and M-06 · Align VLP share redemption and rounding with custody

**M-05.** Withdrawal cooldown follows the account that last deposited. The ERC-20 share token can transfer ownership, while the cooldown metadata is independent of share transfers. As a result, lock state can diverge from the shares it is meant to protect. [VLPVault.sol:19](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vaults/VLPVault.sol#L19) · [VLPVault.sol:41](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vaults/VLPVault.sol#L41) · [VLPVault.sol:54](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vaults/VLPVault.sol#L54)

**M-06.** The conversion can round to zero shares, yet the vault transfers assets and completes the deposit. Conversion also rounds the stored share price before calculating shares. In the existing Foundry test, the first deposit of `1_000e6` raw asset units minted `1_000e6` raw share units, and the test expected `1_000e18`. The vault declares shares using the inherited ERC-20 metadata, with 18 decimals. The test fixture uses six-decimal deposit amounts, while its local ERC-20 mock still inherits 18-decimal metadata. For a six-decimal collateral token, the implementation and existing unit expectation disagree on displayed initial share parity. [VLPVault.sol:19](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vaults/VLPVault.sol#L19) · [VLPVault.sol:31](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vaults/VLPVault.sol#L31) · [VLPVault.t.sol:8](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/test/vaults/VLPVault.t.sol#L8) · [VLPVault.t.sol:23](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/test/vaults/VLPVault.t.sol#L23) · [OpenZeppelin ERC-20 decimals](https://docs.openzeppelin.com/contracts/5.x/api/token/erc20#ERC20-decimals--)

**Options.** Use an explicit withdrawal request with shares escrowed and a maturity date, preserve cooldown on individual share positions, or intentionally make the share token nontransferable. For share units, either express shares in matching asset decimals or keep 18 share decimals and explicitly normalize initial issuance, price reporting and redemption. Define one full-precision conversion policy, a minimum accepted share output, and treatment of yield or residual assets at zero supply. ERC-4626 can standardize conversions and previews, with an explicit extension for the chosen withdrawal policy. Validate initial issuance against a mock that declares the production collateral's decimals, then verify conservation, rounding and withdrawal eligibility as ownership changes. [OpenZeppelin ERC-4626 guide](https://docs.openzeppelin.com/contracts/5.x/erc4626)

### M-07 · Require consent for referral assignment

`linkReferee` takes the referee address as an argument and records a lasting attribution after checking only the existing link, code owner, and relationship between the two identities. It lacks validation of the referee's consent. Reward accrual also depends on an integration the current trading engine does not call. [ReferralRegistry.sol:77](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/referrals/ReferralRegistry.sol#L77) · [ReferralRegistry.sol:89](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/referrals/ReferralRegistry.sol#L89)

Allow self-registration for the simplest flow, or support a domain-separated, expiring signed authorization for relayers. Reconcile historical attributions before paying existing rewards if the module is deployed. Define the source of reward funds and reconcile accrual to the authoritative trade or revenue event.

### M-08 · Bound the cost of staking accounting

`_userTotalBoosted` scans all historical stake records for an account, including withdrawn entries. Pending rewards and voting power call it, and the reward modifier makes several write paths depend on it. Repeated ordinary use can make account-level operations uneconomical or exceed execution limits. [VARStaking.sol:58](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/staking/VARStaking.sol#L58) · [VARStaking.sol:144](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/staking/VARStaking.sol#L144) · [VARStaking.sol:164](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/staking/VARStaking.sol#L164)

Maintain an aggregate boosted balance per account and checkpoint it if used for governance. Make the full history an indexed or paginated read. Verify equivalent rewards and exit behavior across multiple active and withdrawn stakes and define a gas budget over long account histories.

### M-09 · Connect or exclude cross-margin, liquidation and insurance

`LiquidationEngine.liquidate` emits an event without changing a position or settling funds. The trading engine has a separate isolated liquidation path. `MarginEngine` accepts owner-entered equity and maintenance margin and is not read by that path. The visible `InsuranceFund` contains a loss transfer function, but the engine does not call it. [LiquidationEngine.sol:40](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/LiquidationEngine.sol#L40) · [MarginEngine.sol:37](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/margin/MarginEngine.sol#L37) · [VariationalPro.sol:158](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L158) · [InsuranceFund.sol:35](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/InsuranceFund.sol#L35)

Choose a single authoritative liquidation flow. An isolated-margin launch can omit cross-margin and insurance-backed claims from its scope. A broader launch requires a specified account-equity model and a single settlement transaction reconciling position state, liquidator fees, recoveries and backstop use. Verify these transitions across the actual contracts and deployed roles.

### L-01 · Validate schedule timing before accepting funds

Creation checks duration and cliff order, then pulls tokens. The vested view adds offsets to the start under checked arithmetic, so an unrepresentable end time can leave a funded schedule unserviceable. Since the cliff is bounded by duration, validating the end time also bounds cliff addition. [VestingVault.sol:44](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vesting/VestingVault.sol#L44) · [VestingVault.sol:105](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vesting/VestingVault.sol#L105) · [Solidity 0.8.26 integer arithmetic](https://docs.soliditylang.org/en/v0.8.26/types.html#integers)

Validate the end timestamp before transfer and agree on acceptable clock ranges, including backdated or future grants. Use full-precision multiplication and division if wider allocations are supported. Test that every accepted grant remains queryable and claimable over its stated lifetime. [OpenZeppelin Math](https://docs.openzeppelin.com/contracts/5.x/api/utils#Math)

### L-02 · Distinguish a registered order from a settled trade

The fill path checks open status and expiry but lacks an explicit order-existence check. The default status value coincides with `OPEN`. A successful fill changes registry state and emits an event without confirming a trade settlement. This may be acceptable for an explicitly keeper-attested registry, with appropriate assertions and documentation. [LimitOrderBook.sol:32](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/orders/LimitOrderBook.sol#L32) · [LimitOrderBook.sol:71](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/orders/LimitOrderBook.sol#L71) · [ILimitOrderBook.sol:4](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/interfaces/orders/ILimitOrderBook.sol#L4)

Check registration explicitly and use a verified execution reference if registry status is presented as evidence of settlement. Otherwise document the keeper attestation model and name the state accordingly. Validate nonexistent, open, cancelled, filled and expired orders against an explicit lifecycle.

### L-03 · Align governor state with timelock execution

Governor cancellation updates local state without cancelling the stored timelock operation. Governor state can continue to display an expired action as queued. The governor's payable execution forwards ETH to a timelock call with operation value fixed at zero, so ETH sent with such a call can remain in the timelock. [VariationalGovernor.sol:102](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/governance/VariationalGovernor.sol#L102) · [VariationalGovernor.sol:128](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/governance/VariationalGovernor.sol#L128) · [VariationalTimelock.sol:68](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/governance/VariationalTimelock.sol#L68) · [VariationalTimelock.sol:76](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/governance/VariationalTimelock.sol#L76)

Bind each proposal to a unique timelock operation, synchronize cancellation and expiry, and either reject ETH for zero-value operations or make the proposal's value explicit at queue and execution. Validate delay, grace period, cancellation, operation identity, ETH conservation, and admin bootstrap in one lifecycle test suite.

## 4. Additional review notes

| Area | Observation and decision needed |
| --- | --- |
| VAR pause | Token owner pause blocks transfers used by vault funding, claims and staking exits. Decide whether the emergency role should have that scope and rehearse unpause and beneficiary communications. [VARToken.sol:49](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/token/VARToken.sol#L49) |
| Vesting owner | Revocation refunds the current vault owner. Decide whether ownership changes should also change the refund destination. A dedicated treasury recipient or two-step ownership handoff can make that policy explicit. [VestingVault.sol:88](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vesting/VestingVault.sol#L88) · [OpenZeppelin Ownable2Step](https://docs.openzeppelin.com/contracts/5.x/api/access#Ownable2Step) |
| Staking penalties | The contract describes redistribution to remaining stakers, while the visible implementation retains penalties for owner withdrawal. Decide the policy and reconcile reward funding and accrual accordingly. [VARStaking.sol:10](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/staking/VARStaking.sol#L10) · [VARStaking.sol:121](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/staking/VARStaking.sol#L121) · [VARStaking.sol:191](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/staking/VARStaking.sol#L191) |
| Points | The owner-controlled rate applies at redemption, and redemptions are bounded by available pool funds. Confirm whether outstanding points are repriced and whether issuance is a guarantee or a pool-limited entitlement. [PointsDistributor.sol:53](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/rewards/PointsDistributor.sol#L53) · [PointsDistributor.sol:87](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/rewards/PointsDistributor.sol#L87) |
| Multicall | The module uses read-only `staticcall` and has no custody. Include partial failures and bounded batch sizes in frontend and RPC acceptance checks. [Multicall.sol:24](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/utils/Multicall.sol#L24) |

## 5. Verification record

| Check | Evidence and limitations |
| --- | --- |
| Complete project | The full Medusa compile failed at the three parser errors in REL-01 after dependency setup. Integrated settlement, oracle/RFQ, and insurance assurance is still blocked. |
| Medusa 1.5.1 · Accounting | 18 passed, 0 failed. Exercised active vesting, VAR mint/burn/transfer, staking principal and penalty accounting, and VLP deposit, yield and withdrawal accounting. Vesting revocation, initial VLP share-unit parity, and staking reward funding and emission were outside these properties. |
| Medusa 1.5.1 · Trading | 16 passed, 0 failed. Exercised fixed-price trading collateral and escrow, open interest, margin-level classification, order lifecycle, and points redemption. The fixed quote kept trading PnL at zero and did not validate signed funding, adaptive pricing, or insurance settlement. |
| Campaign settings | Same original production sources in isolated temporary projects using Solidity 0.8.26 and OpenZeppelin 5.4.0. Four workers, sequences up to 32 calls, 30-second timeout and 50,000-call target per campaign. The logs show at least 95,427 calls across both campaigns before their reported completion. [Medusa release](https://github.com/crytic/medusa/releases/tag/v1.5.1) · [Medusa fuzzing configuration](https://secure-contracts.com/program-analysis/medusa/docs/src/project_configuration/fuzzing_config.html) |
| Existing Foundry suites | Solidity 0.8.26 compiled 68 files successfully in the isolated workspace. Foundry ran 9 suites and reported **40 passed, 1 failed**. `VLPVaultTest.testDeposit` failed on raw share units. A focused rerun produced the same result. |

The isolated Foundry run omitted the malformed `InsuranceFund`, `PriceOracle`, and `RFQAggregator` sources, the deployment script that imports RFQ, and their dependent [InsuranceFund](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/test/core/InsuranceFund.t.sol), [PriceOracle](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/test/oracle/PriceOracle.t.sol), and [VariationalPro](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/test/core/VariationalPro.t.sol) suites. The remaining production sources and Foundry tests were copied from the reviewed workspace.

## 6. Corrective plan and release options

### Implementation sequence

| Phase | Proposed owner | Exit criteria |
| --- | --- | --- |
| 0 · Establish baseline | Build and release engineering | Restore canonical sources, pin dependencies, recover the complete Foundry suite, and agree on the feature list and deployment manifest. |
| 1 · Close release blockers | Trading, pricing, governance and risk | Select a funded settlement model and verify liability conservation. Enforce price validity and release-safe oracle failure handling. Checkpoint voting power before assigning governance authority. Prove intended roles through a deployment rehearsal. |
| 2 · Close component findings | Token, vault, trading and integrations | Land corrective measures for the enabled modules. Confirm vesting snapshots, market leverage and liquidation parameters, funding cash flows, VLP rounding and withdrawal eligibility, referral consent, and compatible client behavior. |
| 3 · Reverify and approve | QA, risk and release owners | Run all Foundry suites and integrated Medusa properties. Review state and token reconciliation without relying solely on line coverage. Recheck every high finding against the final source and deployment configuration, then document risk-owner sign-off and monitoring. |

### Release options

| Option | Deliverable and gates | Trade-off |
| --- | --- | --- |
| **A · Testnet demonstration** | Restore the build, use test collateral, and publish a manifest describing which integrations and pricing inputs are simulated. | Fastest path to integration feedback. Supplies evidence on deployment and UX while the funded settlement and governance work continues. |
| **B · Standalone vesting release** | Fix M-01 and L-01, confirm VAR and owner roles, run beneficiary entitlement and accounting validation, and deploy only the token and vesting scope required by grants. | Smallest custody surface for a real-token release. Perps, LP shares and governor authority remain gated separately. |
| **C · Staged isolated-margin perps** | Close REL-01, REL-02, H-01 and H-03. Enable only explicitly supported markets with backed settlement, tested market controls, and operational exposure limits. Keep cross-margin and any unfinished funding or backstop features out of the deployment manifest. | Allows a narrower product after the core accounting and oracle work. Caps bound exposure after solvency controls are in place. |
| **D · Full protocol launch** | Deliver funded settlement, authenticated live pricing, integrated margin and liquidation, and snapshot governance. Close all release blockers and high findings and complete integration rehearsal. | Highest scope and verification cost. Required for advertising and operating the full architecture in the README. |

**Recommended path.** Use A to restore integration feedback. Choose B if allocations need to ship before trading. Advance C only once funded settlement, pricing and market controls pass the integrated gates. Assign production authority to governance after H-02 and the timelock lifecycle are verified.

**If contracts are already deployed.** Verify bytecode, ownership, pause status, balances, live positions, and vesting obligations first. The reviewed sources declare no in-place upgrade mechanism. For a replacement deployment, reconcile liabilities at an agreed cutoff, preserve previously earned claims, and confirm funding and ownership before switching entry points. Record the approved owner for each decision and keep release approval tied to the verified deployment addresses.
