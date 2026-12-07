#!/usr/bin/env bash

# Creates or updates the GitHub release of a stable version tag, with the
#   CHANGELOG.md of the tagged commit as its body.
#
# Usage: publish.sh TAG
#
# Environment:
#   GH_TOKEN  token allowed to write releases (not needed with DRY_RUN)
#   GH_REPO   repository, e.g. zammad/zammad
#   DRY_RUN   if set, print the release instead of publishing it

set -o errexit
set -o nounset
set -o pipefail

TAG=$1

if [[ ! $TAG =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
then
  echo "::error::${TAG} is not a stable version tag."
  exit 1
fi

git fetch --quiet --depth=1 origin "+refs/tags/${TAG}:refs/tags/${TAG}"
CHANGELOG=$(git show "${TAG}:CHANGELOG.md")

# The develop branch carries a placeholder for the next release, which must not be published.
TITLE="# Change Log for Zammad ${TAG}"
if [[ $(head -n 1 <<< "$CHANGELOG") != "$TITLE" ]]
then
  echo "::error::CHANGELOG.md of ${TAG} does not start with '${TITLE}'."
  exit 1
fi

# The title repeats the release name. CHANGELOG.md links BREAKING_CHANGES.md relatively,
#   which does not resolve in a release body.
NOTES=$(
  tail -n +2 <<< "$CHANGELOG" \
    | sed "s#](BREAKING_CHANGES.md#](https://github.com/${GH_REPO}/blob/${TAG}/BREAKING_CHANGES.md#g"
)

# Patch releases of older release lines must not take the "Latest" badge from a newer one.
#   A failed lookup must stop the script rather than count as "no releases yet".
LATEST=$(gh release view --json tagName --jq .tagName)
if [[ $(printf '%s\n' "$LATEST" "$TAG" | sort -V | tail -n 1) == "$TAG" ]]
then
  LATEST_FLAG=--latest
else
  LATEST_FLAG=--latest=false
fi

if [[ -n ${DRY_RUN:-} ]]
then
  echo "Release ${TAG} (${LATEST_FLAG}, current latest: ${LATEST}):"
  echo "$NOTES"
  exit 0
fi

# Updating instead of failing keeps a re-run harmless.
if gh release view "$TAG" > /dev/null 2>&1
then
  gh release edit "$TAG" --title "$TAG" --notes "$NOTES" "$LATEST_FLAG"
else
  gh release create "$TAG" --verify-tag --title "$TAG" --notes "$NOTES" "$LATEST_FLAG"
fi
