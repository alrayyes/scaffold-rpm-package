#!/usr/bin/env sh
set -eu

# Dispatches ci and release when main's head has no ci run. Needs gh, GH_TOKEN
# and GITHUB_REPOSITORY. main-checks.yml runs it.

sha=$(gh api "repos/$GITHUB_REPOSITORY/commits/main" --jq .sha)
runs=$(gh api "repos/$GITHUB_REPOSITORY/actions/workflows/ci.yml/runs?head_sha=$sha" --jq .total_count)
if [ "$runs" -eq 0 ]; then
	gh workflow run ci.yml --ref main --repo "$GITHUB_REPOSITORY"
	gh workflow run release-please.yml --ref main --repo "$GITHUB_REPOSITORY"
fi
