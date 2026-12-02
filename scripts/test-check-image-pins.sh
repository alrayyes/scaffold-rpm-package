#!/usr/bin/env sh
set -eu

# Cases for scripts/check-image-pins.sh: one image pinned at two versions across
# the Dockerfiles, workflows, scripts, docs and lefthook.yml. Each case builds a
# fixture tree. The last one reads the repository's own files, which is what
# fails when a bot has moved one copy and not the other.

here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail=0
n=0

a="sha256:$(printf '%064d' 1)"
b="sha256:$(printf '%064d' 2)"

# case_ <name> <pass|fail> <Dockerfile line> <lefthook line> [workflow line]
case_() {
	n=$((n + 1))
	mkdir -p "$work/$n/.github/workflows"
	printf '%s\n' "$3" >"$work/$n/Dockerfile"
	printf '%s\n' "$4" >"$work/$n/lefthook.yml"
	printf '%s\n' "${5:-name: ci}" >"$work/$n/.github/workflows/ci.yml"
	if sh "$here/check-image-pins.sh" "$work/$n" >/dev/null 2>&1; then got=pass; else got=fail; fi
	if [ "$got" = "$2" ]; then
		echo "ok   $1"
	else
		echo "FAIL $1: expected $2, got $got"
		fail=1
	fi
}

case_ "the same pin twice" pass "FROM fedora:41@$a" "      fedora:41@$a"
case_ "a release behind" fail "FROM fedora:41@$a" "      fedora:40@$a"
case_ "a patch release behind in a workflow" fail "FROM hadolint/hadolint:v2.15.1@$a" "name: x" "      image: hadolint/hadolint:v2.14.0@$b"
case_ "another variant of the same release" pass "FROM hadolint/hadolint:v2.15.1@$a" "      hadolint/hadolint:v2.15.1-alpine@$b"
case_ "a minor tag against a patch tag" pass "FROM golang:1.27.4-bookworm@$a" "      golang:1.27-bookworm@$b"
case_ "a minor tag behind" fail "FROM golang:1.27.4-bookworm@$a" "      golang:1.26-bookworm@$b"
case_ "one tag on two digests" fail "FROM archlinux:base-devel@$a" "      archlinux:base-devel@$b"
case_ "a named tag on one digest" pass "FROM archlinux:base-devel@$a" "      archlinux:base-devel@$a"
case_ "a digest on one side only" pass "FROM hadolint/hadolint:v2.15.1@$a" "      hadolint/hadolint:v2.15.1"
case_ "different images never compare" pass "FROM fedora:41@$a" "      node:24.19.0-alpine@$b"
case_ "a host and port is not an image" pass "FROM fedora:41@$a" "      url: localhost:8080 and 127.0.0.1:1314"

# A script or a doc names the image too, and a test script's made-up pin is a fixture.
mkdir -p "$work/doc/scripts"
printf 'FROM fedora:41@%s\n' "$a" >"$work/doc/Dockerfile"
printf 'Run it in fedora:40@%s.\n' "$b" >"$work/doc/CONTRIBUTING.md"
if sh "$here/check-image-pins.sh" "$work/doc" >/dev/null 2>&1; then
	echo "FAIL a stale pin in the docs: expected fail, got pass"
	fail=1
else
	echo "ok   a stale pin in the docs"
fi
rm "$work/doc/CONTRIBUTING.md"
printf 'image="fedora:1@%s"\n' "$b" >"$work/doc/scripts/test-thing.sh"
if sh "$here/check-image-pins.sh" "$work/doc" >/dev/null 2>&1; then
	echo "ok   a test script's fixture pin is ignored"
else
	echo "FAIL a test script's fixture pin is ignored"
	fail=1
fi

# Agent worktrees and other tools' trees hold older copies of the files. They are not this
# repository's pins.
mkdir -p "$work/wt/.claude/worktrees/old" "$work/wt/node_modules/pkg" "$work/wt/web/node_modules/pkg"
printf 'FROM fedora:41@%s\n' "$a" >"$work/wt/Dockerfile"
printf 'FROM fedora:40@%s\n' "$b" >"$work/wt/.claude/worktrees/old/Dockerfile"
printf 'FROM fedora:40@%s\n' "$b" >"$work/wt/web/node_modules/pkg/Dockerfile"
if sh "$here/check-image-pins.sh" "$work/wt" >/dev/null 2>&1; then
	echo "ok   .claude worktrees and nested node_modules are ignored"
else
	echo "FAIL .claude worktrees and nested node_modules are ignored"
	fail=1
fi

# The repository's own files.
if sh "$here/check-image-pins.sh" >/dev/null 2>&1; then
	echo "ok   the repository's own pins agree"
else
	echo "FAIL the repository's own pins disagree:"
	sh "$here/check-image-pins.sh" 2>&1 | sed 's/^/       /' || true
	fail=1
fi

exit "$fail"
