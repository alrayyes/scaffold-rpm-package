#!/usr/bin/env sh
set -eu

# Cases for scripts/dispatch-main-checks.sh, with gh stubbed on PATH.

here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/gh" <<'EOF'
#!/usr/bin/env sh
case "$*" in
"api repos/o/r/commits/main --jq .sha") echo abc123 ;;
"api repos/o/r/actions/workflows/ci.yml/runs?head_sha=abc123 --jq .total_count") echo "$RUNS" ;;
"workflow run "*) echo "$*" >>"$LOG" ;;
*) echo "unexpected: gh $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$tmp/gh"

fail=0

# check <name> <ci runs on main's head> <expected dispatches>
check() {
	: >"$tmp/log"
	PATH="$tmp:$PATH" LOG="$tmp/log" RUNS="$2" GITHUB_REPOSITORY=o/r "$here/dispatch-main-checks.sh"
	got=$(cat "$tmp/log")
	if [ "$got" = "$3" ]; then
		echo "ok   $1"
	else
		echo "FAIL $1: expected [$3], got [$got]"
		fail=1
	fi
}

check "a head with no ci run gets ci and release" 0 "workflow run ci.yml --ref main --repo o/r
workflow run release-please.yml --ref main --repo o/r"
check "a head with a ci run is left alone" 1 ""

# gh refuses to dispatch a workflow that doesn't declare the trigger.
for wf in ci.yml release-please.yml; do
	if sed -n '/^on:/,/^[a-z-]*:/{/^on:/!p;}' "$here/../.github/workflows/$wf" | grep -q '^  workflow_dispatch:'; then
		echo "ok   $wf can be dispatched"
	else
		echo "FAIL $wf lacks workflow_dispatch under on:"
		fail=1
	fi
done

exit "$fail"
