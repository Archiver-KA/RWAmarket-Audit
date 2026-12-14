# RWAmarket final audit and offline build report

**Status date** · 14 December 2026 (ICT, UTC+07:00)  
**Review scope** · Local `main` working tree based on commit `94eefaa`, with the dependency setup applied  
**Release decision** · Hold real-funds trading and any transfer of production authority to the governor

## Executive summary

The local Foundry environment is configured and all nine external import paths resolve. The full offline build still stops on three pre-existing Solidity parser errors in `InsuranceFund.sol`, `PriceOracle.sol`, and `RFQAggregator.sol`. The first dependency-backed trial compiled **35 repository Solidity files plus dependencies (68 compiler inputs)** in the independent subset. A current recheck accepted those build artifacts and reran **41 tests across nine suites**. **40 passed and one failed**, reproducing the existing VLP share-unit mismatch.

The audit register contains **18 findings** across both rounds, including three High findings. The release-critical questions are how profitable settlements are funded, how trading validates prices, and how governance fixes voting entitlement for each proposal. The standalone vesting path has separate gates for revocation accounting and schedule timing. The dependency setup and this report did not change Solidity source, tests, or deployment scripts. [Round 1 audit](INTERNAL_AUDIT.md) · [Round 2 audit](ROUND_2_AUDIT.md)

## 1. Evidence and current checkout

| Stage | Established result | Relevance to this checkout |
| --- | --- | --- |
| Round 1 audit | 17 findings, including the full-build blockers, funded settlement, governance snapshots, pricing, and vesting. It recorded remediation and release options. | Baseline for the consolidated register. [Round 1 audit](INTERNAL_AUDIT.md) |
| Round 2 audit | Added R2-01, a potential signed arithmetic range issue, for 18 findings total. Extended scoped testing with three-beneficiary vesting, Slither, Halmos and SMTChecker. | Historical analysis still applies to the same source, tests and scripts. It used temporary dependency fixtures. [Round 2 audit](ROUND_2_AUDIT.md) |
| Repository dependency setup | Installed OpenZeppelin Contracts **5.4.0** and forge-std **1.9.7** byte-for-byte from the cached audit packages. Added explicit remappings and pinned Cancun in the Foundry profile. | Both packages are present in the working tree's ignored `lib/` directory. Versions for a fresh installation are recorded in the profile comment. [Foundry profile](../evidence/environment/foundry.toml) · [Remappings](../evidence/environment/remappings.txt) |
| Final consolidation and offline recheck | Compared 43 files with the Round 2 SHA-256 manifest. All 42 source, test and script files matched. `foundry.toml` was the sole change within the historical manifest. `remappings.txt` was added outside that manifest. | The parser failures and VLP test result reproduced with the current repository configuration. [Round 2 source manifest](../evidence/round-2/source-before.sha256) · [Latest full build](../evidence/final-offline-trial/full-build.log) · [Latest test run](../evidence/final-offline-trial/independent-tests.log) |

The Round 2 dependency warning refers to the checkout before setup. The current local checkout has the dependencies and explicit remappings. A fresh checkout still needs to populate `lib/` and provision the pinned compiler before running offline. The current review covers local source and test evidence. Live bytecode, privileged keys, configured price feeds, counterparty funding, reserves, and deployed balances remain unverified.

## 2. Offline trial build

**Resolved configuration** · Foundry 1.5.1, Solidity 0.8.26, Cancun EVM, optimizer enabled with 200 runs, and `via_ir = true`. Explicit remappings map `@openzeppelin/contracts/` to `lib/openzeppelin-contracts/contracts/` and `forge-std/` to `lib/forge-std/src/`. Dependency autodetection is disabled. The trial used the installed library and compiler caches. [Foundry profile](../evidence/environment/foundry.toml) · [Remappings](../evidence/environment/remappings.txt)

### Full build

`forge build --offline` exits **1** with Solidity error **7858**, `Expected pragma, import directive or contract/interface/library/struct/enum/constant/function/error definition.` It reports the same three locations after dependency installation and on the current incremental recheck. [Initial dependency-backed build](../evidence/dependency-setup/full-build.log) · [Current full build](../evidence/final-offline-trial/full-build.log)

| Location | Compiler-highlighted token |
| --- | --- |
| [InsuranceFund.sol:65:1](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/InsuranceFund.sol#L65) | Closing `}` |
| [PriceOracle.sol:9:5](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/PriceOracle.sol#L9) | `constructor` |
| [RFQAggregator.sol:83:1](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/RFQAggregator.sol#L83) | Closing `}` |

### Independent compilation and tests

The first trial compiled the independent source set successfully with warnings. The latest build exited **0** after finding no changes in the same 35 roots. The verified subset includes `VariationalPro`, `LiquidationEngine`, `ChainlinkAdapter`, `MarginEngine`, `VestingVault`, `VLPVault`, `VARToken`, `VARStaking`, the governor and timelock, orders, points, referrals, Multicall, and their applicable interfaces and libraries. `VariationalPro` compiles against the RFQ interface, while its integration suite imports the malformed implementation. [Initial independent build](../evidence/dependency-setup/independent-build.log) · [Current independent build](../evidence/final-offline-trial/independent-build.log)

The trial excluded the three malformed sources, `script/deploy/Deploy.s.sol`, and the `InsuranceFund`, `PriceOracle`, and `VariationalPro` test files. Among the included suites, vesting, staking, governor, margin, orders, points, referrals, and Multicall passed. VLP passed two of three tests. `VLPVaultTest.testDeposit` received **1,000,000,000** raw shares and expected **1,000,000,000,000,000,000**. This is a runtime assertion failure, distinct from the full-build parser errors. The test fixture uses six-decimal-sized deposit inputs and inherits 18-decimal ERC-20 metadata, so asset and share decimal conventions need a product decision before changing code or assertions. [VLP test](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/test/vaults/VLPVault.t.sol#L23) · [Current test log](../evidence/final-offline-trial/independent-tests.log)

The offline subset can be reproduced from the repository root after populating `lib/` and caching the pinned compiler:

```powershell
forge build --offline

$blocked = @(
    'src/core/InsuranceFund.sol',
    'src/core/PriceOracle.sol',
    'src/core/RFQAggregator.sol',
    'test/core/InsuranceFund.t.sol',
    'test/oracle/PriceOracle.t.sol',
    'test/core/VariationalPro.t.sol',
    'script/deploy/Deploy.s.sol'
)
$roots = @(rg --files src test script -g '*.sol' |
    ForEach-Object { $_.Replace('\', '/') } |
    Where-Object { $_ -notin $blocked })
forge build --offline --names @roots
forge test --offline --skip @blocked
```

## 3. What the audit evidence supports

| Evidence | Result | Boundaries |
| --- | --- | --- |
| Medusa, Round 1 | 34 entries passed across the accounting and trading campaigns. | Scoped accounting and fixed-quote trading. Both reports use these results as finite test evidence. [Round 1 verification record](INTERNAL_AUDIT.md#5-verification-record) |
| Medusa, Round 2 | 47 entries passed with zero failures, including nine automatically registered getters. | Three-beneficiary active vesting and scoped accounting. The trading fixture used a fixed quote. Revoked grants, moving prices, losing or profitable reserve settlement, and insurance/liquidation integration remain unverified by these campaigns. [Accounting log](../evidence/round-2/accounting/medusa.log) · [Trading log](../evidence/round-2/trading/medusa.log) |
| Foundry stateful invariants | Two active-grant properties passed with 4,608 handler calls per property and no unexpected handler reverts. | The harness covered ordinary funded nonrevocable grants and per-beneficiary claim reconciliation. [Invariant log](../evidence/round-2/verification/forge-invariants.log) |
| Slither | 70 diagnostics, including five Medium and zero High detector alerts. | Compilable production subset plus dependencies. Detector ratings are separate from the three source-reviewed High findings. [Detector output](../evidence/round-2/slither-project/slither-results.json) |
| Halmos and Solidity SMTChecker | Halmos verified two scoped MarginEngine properties. A third threshold check timed out. SMTChecker verified two bounded PnL arithmetic properties with the local Z3 callback. | Properties cover authorized account isolation, zero maintenance, and specified PnL arithmetic over bounded inputs. They do not resolve funded settlement, full-domain arithmetic, or market integration. [Halmos log](../evidence/round-2/verification/halmos-default-out.log) · [SMTChecker log](../evidence/round-2/verification/smt-callback-iterative.log) |
| Foundry source coverage | 53.89% lines and 12.26% branches on the Round 2 isolated suite. | The denominator excludes the malformed modules. The coverage run used minimum IR optimization and retained the failed VLP assertion in its output. [Coverage log](../evidence/round-2/foundry-suites/forge-coverage-report.log) |

## 4. Consolidated findings

All 18 entries remain open for the relevant release scope. The dependency-install portion of REL-01 is complete locally. Round 2 treats REL-01 as an informational security classification and a release blocker. REL-02 is Medium and prevents an integrated release until deployment wiring is verified. The findings below use the Round 2 evidence statuses.

| ID | Rating and evidence | Required corrective outcome |
| --- | --- | --- |
| REL-01 | Build blocker · confirmed by the current compiler | Restore the canonical sources of all three malformed contracts and pass a full offline build and the dependent test suites. |
| REL-02 | Medium · confirmed deployment gap | Supply a deployment manifest and verify component addresses, owner assignments, role handoffs, and dependencies. [Deploy script](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/script/deploy/Deploy.s.sol#L19) |
| H-01 | High · source-confirmed settlement accounting gap | Ensure credited realized PnL has a corresponding funded debit and reconcile custody, liabilities, and reserves over settlement and withdrawal. [Trading settlement](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L121) |
| H-02 | High if production governance authority is assigned · source-confirmed | Use historical boosted voting entitlements fixed for each proposal and verify the full timelock lifecycle before handoff. [Governor voting](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/governance/VariationalGovernor.sol#L82) |
| H-03 | High · source-confirmed consumer gap, upstream policy unverified | Enforce price validity, units and freshness at the relevant consumer boundary, then verify the configured adapters and failure handling end to end. [Trading price consumption](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L80) |
| M-01 | Medium · source-confirmed | Freeze the revoked grant's vested entitlement and verify that unpaid vested amounts remain available. [Vesting revocation](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vesting/VestingVault.sol#L88) |
| M-02 | Medium · source-confirmed | Enforce configured per-market and global leverage limits consistently. [Market configuration](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L209) |
| M-03 | Medium · source-confirmed | Use current position equity and margin for risk display and liquidation eligibility. [Margin top-up](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L148) |
| M-04 | Medium · confirmed implementation gap | Define, fund and verify signed funding cash flows, or limit release scope to zero funding. [Funding logic](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/VariationalPro.sol#L182) |
| M-05 | Medium · potential, depends on intended transfer policy | Specify how withdrawal eligibility follows positions or share ownership and verify transfers and redemption. [VLP withdrawal](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vaults/VLPVault.sol#L54) |
| M-06 | Medium · share-unit test failure reproduced, zero-share conversion confirmed in source | Define collateral/share decimals and rounding. Require a valid share output before accepting assets. [VLP deposit](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vaults/VLPVault.sol#L41) |
| M-07 | Medium · potential, depends on the referral consent model | Define consent and bind attribution to the verified referee or approved authorization. [Referral linking](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/referrals/ReferralRegistry.sol#L77) |
| M-08 | Medium · lifetime scan confirmed in source | Maintain bounded staking aggregates or checkpoints and verify rewards and exits for long-lived accounts. [Staking aggregation](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/staking/VARStaking.sol#L164) |
| M-09 | Medium · confirmed integration gap | Define one authoritative liquidation path and verify reconciliation with margin and insurance, or exclude unfinished features from the release scope. [Liquidation engine](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/core/LiquidationEngine.sol#L40) |
| L-01 | Low · source-confirmed | Validate the representable vesting end before accepting grant funds. [Schedule validation](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/vesting/VestingVault.sol#L44) |
| L-02 | Low · confirmed implementation gap | Validate order existence and define whether fill status attests to a completed settlement. [Order fill](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/orders/LimitOrderBook.sol#L71) |
| L-03 | Low · confirmed implementation gap | Keep proposal and timelock state, operation identity, cancellation, expiry, and value consistent. [Governor execution](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/governance/VariationalGovernor.sol#L102) |
| R2-01 | Low · potential, depends on enforced numerical bounds | Specify and check the supported signed arithmetic domain for prices, size, escrow and settlement. [PnL arithmetic](https://github.com/Archiver-KA/RWAmarket/blob/94eefaa0a17c25a76d781204fb9454a8a32ccefd/src/libraries/PositionMath.sol#L20) |

## 5. Release gates and next decision

1. **Build and test baseline.** Restore the canonical core sources, retain the verified dependency versions, and pass the entire offline build and test suite. Resolve the VLP assertion through an agreed share-unit policy and appropriate tests.
2. **Testnet demonstration.** After restoring the build, use test collateral and an explicit deployment manifest that identifies simulated services and the features enabled.
3. **Standalone vesting.** Close M-01 and L-01, validate beneficiary entitlement and vault custody, and confirm the intended VAR and vault-owner authority before funding live grants.
4. **Real-funds trading.** Close H-01 and H-03, reconcile liabilities to funded custody through integrated positive and negative PnL scenarios, and validate the configured market, liquidation and failure policies before taking live exposure.
5. **Production governance and full-stack release.** Close H-02 and L-03, rehearse the authority transfer and voting-to-execution lifecycle, and verify deployment roles, reserves, and any advertised margin and insurance integrations.

The local setup is ready for remediation work. Full compilation, the VLP test, and the remaining release gates are open. Original audit reports and raw trial logs are linked above for traceability. The Round 2 and trial-log links point to evidence in this archive.
