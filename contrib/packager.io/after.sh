#!/bin/bash
#
# packager.io after script
#

PATH=$(pwd)/bin:$(pwd)/vendor/bundle/bin:$(pwd)/.heroku/node/bin:$PATH

SYFT_VERSION=1.58.0
SYFT_SHA256=8bf6b1b9f1cd0b9eaca595f8f4b45f5d2815850a5b0f78d31fac0023772d24e8

set -eux

# The JS dependencies only exist compiled into the assets. Their SBOM is generated while
#   node_modules still exists, which provides the licenses.
pnpm sbom --prod --sbom-format cyclonedx --sbom-type application > pnpm-lock.cdx.json

# cleanup
script/build/cleanup.sh

# Ship the SBOM of the package contents as sbom.cdx.json, scanned after the cleanup so it
#   lists only what ends up in the package.
SYFT_DIR=$(mktemp -d)
curl -fsSL -o "${SYFT_DIR}/syft.tar.gz" "https://github.com/anchore/syft/releases/download/v${SYFT_VERSION}/syft_${SYFT_VERSION}_linux_amd64.tar.gz"
echo "${SYFT_SHA256}  ${SYFT_DIR}/syft.tar.gz" | sha256sum --check --strict
tar -xzf "${SYFT_DIR}/syft.tar.gz" -C "${SYFT_DIR}" syft

"${SYFT_DIR}/syft" scan dir:. \
  --profile installation \
  --source-name zammad \
  --source-version "$(cat VERSION)" \
  --output cyclonedx-json=sbom.cdx.json

rm -rf "${SYFT_DIR}" pnpm-lock.cdx.json

# Build tools can leave world-writable files behind (e.g. npm sets its global config to 0666),
#   and the package keeps the modes. Symlinks are skipped, chmod would change their target.
find . ! -type l -perm -0002 -exec chmod o-w {} +
