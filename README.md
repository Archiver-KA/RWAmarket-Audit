# RWAmarket - Audit

This archive contains the internal RWAmarket audit reports and their supporting evidence. The consolidated status date is **14 December 2026 (ICT)**.

## Executive summary

**Release decision** · Hold real-funds trading and production governor authority. The three High findings concern funded settlement, proposal-wide voting snapshots, and price validation. A standalone vesting release has separate gates for revocation accounting and schedule timing. [Release gates](reports/FINAL_AUDIT_REPORT.md#5-release-gates-and-next-decision)

**Build and test status** · All dependency imports resolve. The full offline build stops at parser errors in `InsuranceFund.sol`, `PriceOracle.sol`, and `RFQAggregator.sol`. The independent build covers 35 repository Solidity files. Its nine test suites recorded **40 passes and one failure**, the VLP share-unit mismatch. [Build log](evidence/final-offline-trial/full-build.log) · [Test log](evidence/final-offline-trial/independent-tests.log)

## Severity matrix

The consolidated register contains **18 open findings**, including 15 confirmed and three potential findings. The counts use the Round 2 severity and evidence classifications. [Findings and evidence](reports/ROUND_2_AUDIT.md#5-findings-and-evidence)

| Severity | Confirmed | Potential | Total | Finding IDs |
| --- | ---: | ---: | ---: | --- |
| Critical | 0 | 0 | 0 | — |
| High | 3 | 0 | 3 | H-01 to H-03 |
| Medium | 8 | 2 | 10 | REL-02, M-01 to M-09 |
| Low | 3 | 1 | 4 | L-01 to L-03, R2-01 |
| Informational | 1 | 0 | 1 | REL-01 |
| **Total** | **15** | **3** | **18** | |

REL-01 is informational in the security register and blocks the full build. REL-02 blocks an integrated release until deployment wiring is verified. H-02 carries High impact if the governor receives production authority. [Consolidated register](reports/FINAL_AUDIT_REPORT.md#4-consolidated-findings)

## Reports

| Report | What you will find |
| --- | --- |
| [Final audit and offline build report](reports/FINAL_AUDIT_REPORT.md) | Current build and test status, the 18-item findings register, and release gates |
| [Round 1 internal audit](reports/INTERNAL_AUDIT.md) | Initial source review, remediation options, and release sequencing |
| [Round 2 internal audit](reports/ROUND_2_AUDIT.md) | Stateful testing, coverage, invariant inventory, static analysis, and bounded symbolic verification |

## Evidence

| Collection | Starting points |
| --- | --- |
| Local dependency setup | [Full build](evidence/dependency-setup/full-build.log), [independent build](evidence/dependency-setup/independent-build.log), [tests](evidence/dependency-setup/independent-tests.log) |
| Final offline trial | [Full build](evidence/final-offline-trial/full-build.log), [independent build](evidence/final-offline-trial/independent-build.log), [tests](evidence/final-offline-trial/independent-tests.log) |
| Round 1 verification | [Foundry log](evidence/round-1/foundry/forge-isolated.log), [Medusa accounting coverage](evidence/round-1/medusa/campaign/crytic-export/coverage/coverage_report.html), [Medusa trading coverage](evidence/round-1/medusa/trading/crytic-export/coverage/coverage_report.html) |
| Round 2 verification | [Foundry coverage log](evidence/round-2/foundry-suites/forge-coverage-report.log), [Medusa accounting coverage](evidence/round-2/accounting/round2-corpus/coverage/coverage_report.html), [Medusa trading coverage](evidence/round-2/trading/round2-corpus/coverage/coverage_report.html), [Slither results](evidence/round-2/slither-project/slither-results.json), [Slither graphs](evidence/round-2/slither-project/graphs.zip), [Halmos log](evidence/round-2/verification/halmos-default-out.log), [SMTChecker log](evidence/round-2/verification/smt-callback-iterative.log) |
| Environment and provenance | [Foundry profile](evidence/environment/foundry.toml), [remappings](evidence/environment/remappings.txt), [Round 2 source fingerprints](evidence/round-2/source-before.sha256), [archive checksums](SHA256SUMS) |

Download HTML coverage reports to open the interactive view locally. The audit reports point to the [reviewed source commit](https://github.com/Archiver-KA/RWAmarket/tree/94eefaa0a17c25a76d781204fb9454a8a32ccefd). Source links require access to the private RWAmarket repository. Original audit reports are preserved at their source locations, and the copies here use archive-relative evidence links.

Evidence includes the selected test and build logs, coverage outputs, detector and solver results, static analysis graphs, authored audit harnesses, and configuration snapshots. The archive omits tool installations, compiled caches, dependency checkout trees, and fuzz corpus replay files. UTF-16 and UTF-8 BOM logs were converted to UTF-8 for browsing. The checksums describe the archived files.
