#!/usr/bin/env bash
# C11-LAB16 check: runs the pipeline's .NET steps locally and inspects azure-pipelines.yml. PASS/FAIL lines; non-zero on failure.
# After setup.sh it must FAIL; after the fixes (or solution.sh) it must PASS. Needs the .NET 10 SDK and network access to nuget.org.
set -uo pipefail
LAB_DIR="${LAB_DIR:-$HOME/c11-lab16}"
cd "$LAB_DIR/inventory-api" 2>/dev/null || { echo "FAIL $LAB_DIR/inventory-api missing (run setup.sh)"; exit 1; }
FAILS=0
ok()  { echo "PASS $1"; }
bad() { echo "FAIL $1"; FAILS=$((FAILS+1)); }
RES="$LAB_DIR/results"
rm -rf "$RES"

if dotnet --version >/dev/null 2>&1; then ok "a compatible .NET SDK is selected by global.json ($(dotnet --version))"; else bad "no compatible SDK for global.json"; fi
if dotnet restore --locked-mode >/dev/null 2>&1; then ok "restore --locked-mode succeeds"; else bad "restore --locked-mode fails (feed or lock file)"; fi
if dotnet build -c Release --no-restore >/dev/null 2>&1; then ok "build succeeds with warnings as errors"; else bad "build fails"; fi
dotnet test -c Release --no-build --logger "trx;LogFileName=results.trx" --collect:"XPlat Code Coverage" --results-directory "$RES" >/dev/null 2>&1
trx=$(find "$RES" -name '*.trx' 2>/dev/null | head -1)
if [ -n "$trx" ]; then
  passed=$(grep -o 'outcome="Passed"' "$trx" | wc -l)
  failed=$(grep -o 'outcome="Failed"' "$trx" | wc -l)
  if [ "$passed" -ge 6 ] && [ "$failed" -eq 0 ]; then ok "$passed tests passed, none failed"; else bad "tests: $passed passed, $failed failed (expected at least 6 passed)"; fi
else
  bad "no TRX results: tests were not discovered (a green run with zero tests)"
fi
if find "$RES" -name 'coverage.cobertura.xml' 2>/dev/null | grep -q .; then ok "coverage report produced"; else bad "no coverage.cobertura.xml"; fi

P=azure-pipelines.yml
for needle in 'UseDotNet@2' 'NuGetAuthenticate@1' 'Cache@2' 'PublishTestResults@2' 'PublishCodeCoverageResults@2' '--locked-mode' 'PublishContainer'; do
  if grep -q -- "$needle" "$P"; then ok "pipeline contains $needle"; else bad "pipeline is missing $needle"; fi
done
if grep -q 'failTaskOnMissingResultsFile: true' "$P"; then ok "missing test results fail the pipeline"; else bad "failTaskOnMissingResultsFile: true is not set"; fi
if [ -f scripts/version.sh ] && grep -q 'version.sh' "$P"; then ok "version is derived by scripts/version.sh"; else bad "version script not used"; fi
if [ "$FAILS" -eq 0 ]; then echo "ALL CHECKS PASSED"; exit 0; else echo "$FAILS check(s) failed"; exit 1; fi
