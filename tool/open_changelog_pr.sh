#!/usr/bin/env bash
# Open (or reuse) the generated changelog pull request.
#
# The changelog job runs on every push to main and is idempotent: an already
# open PR for the generated branch is a normal success. Every other outcome -
# a failed query, a failed create, or a create race that still leaves no PR -
# exits non-zero with a diagnostic instead of being swallowed by `|| true`.
#
# Required environment:
#   GH_TOKEN  Token used by `gh` (uhibot App token). Never printed.
#   REPO      owner/repo, passed to `gh` explicitly so it does not infer the
#             repository from a remote URL that may embed credentials.
# Optional:
#   BRANCH (ci/changelog), BASE (main), TITLE, BODY, LABEL (c: process).
set -euo pipefail

repo=${REPO:?REPO is required}
branch=${BRANCH:-ci/changelog}
base=${BASE:-main}
title=${TITLE:-docs: regenerate CHANGELOG.md from merged pull requests}
body=${BODY:-Automated changelog regeneration from merged PRs since last tag.}
label=${LABEL:-c: process}

# Print the number of open PRs for $branch -> $base. A gh/API failure exits
# non-zero and is never read as "no PR exists".
count_open_pr() {
  gh pr list \
    --repo "$repo" \
    --head "$branch" \
    --base "$base" \
    --state open \
    --json number \
    --jq 'length'
}

existing=$(count_open_pr)
if [ "$existing" -gt 0 ]; then
  echo "Changelog PR already open for ${branch} -> ${base} (count=${existing}); nothing to do."
  exit 0
fi

if create_output=$(gh pr create \
      --repo "$repo" \
      --title "$title" \
      --body "$body" \
      --base "$base" \
      --head "$branch" \
      --label "$label" 2>&1); then
  echo "Created changelog PR: ${create_output}"
  exit 0
fi

# A concurrent run may have created the PR between the query and the create.
# Re-check once: only an existing PR turns this failure into success, and a
# failed re-query propagates instead of hiding the create error.
if existing=$(count_open_pr) && [ "$existing" -gt 0 ]; then
  echo "Changelog PR was created by a concurrent run (count=${existing}); nothing to do."
  exit 0
fi

echo "::error::failed to create changelog PR for ${branch} -> ${base}: ${create_output}" >&2
exit 1
