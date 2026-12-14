from pathlib import Path
import json
import subprocess

import z3


def compile_solidity(request):
    result = subprocess.run(
        [str(Path("solc-existing.exe").resolve()), "--standard-json"],
        input=json.dumps(request),
        text=True,
        capture_output=True,
        timeout=35,
        check=True,
    )
    return json.loads(result.stdout)


sources = (
    "src/ArithmeticProperties.sol",
    "src/libraries/PositionMath.sol",
    "src/interfaces/core/IVariationalPro.sol",
)
request = {
    "language": "Solidity",
    "sources": {name: {"content": Path(name).read_text(encoding="utf-8")} for name in sources},
    "settings": {
        "optimizer": {"enabled": True, "runs": 200},
        "viaIR": True,
        "evmVersion": "cancun",
        "modelChecker": {
            "contracts": {sources[0]: ["ArithmeticProperties"]},
            "engine": "bmc",
            "solvers": ["smtlib2"],
            "targets": ["assert"],
            "timeout": 10000,
            "showProvedSafe": True,
        },
        "outputSelection": {"*": {"*": ["abi"]}},
    },
}
Path("smt-request.json").write_text(json.dumps(request, indent=2), encoding="utf-8")
responses = {}
query_results = {}
final = {}
print(f"Z3 {z3.get_version_string()}.")
for round_number in range(1, 9):
    if responses:
        request["auxiliaryInput"] = {"smtlib2responses": responses}
    final = compile_solidity(request)
    queries = final.get("auxiliaryInputRequested", {}).get("smtlib2queries", {})
    pending = {key: query for key, query in queries.items() if key not in responses}
    print(f"Round {round_number}: {len(queries)} requested, {len(pending)} new.")
    if not pending:
        break
    for key, query in pending.items():
        solver = z3.Solver()
        solver.set(timeout=10000)
        solver.from_string(query.split("(check-sat", 1)[0])
        outcome = solver.check()
        query_results[key] = str(outcome)
        responses[key] = f"{outcome}\n" if outcome != z3.sat else "unknown\n"
        print(f"{key} {outcome}")
        if outcome == z3.unknown:
            print(f"  solver reason: {solver.reason_unknown()}")
        elif outcome == z3.sat:
            print("  Satisfiable query returned as unknown to the compiler without requesting a model.")
diagnostics = final.get("errors", [])
Path("smt-query-results.json").write_text(json.dumps(query_results, indent=2), encoding="utf-8")
Path("smt-final-diagnostics.json").write_text(json.dumps(diagnostics, indent=2), encoding="utf-8")
for diagnostic in diagnostics:
    print(diagnostic.get("formattedMessage", diagnostic.get("message", "")))
if not query_results or any(item["severity"] == "error" for item in diagnostics):
    raise SystemExit(1)