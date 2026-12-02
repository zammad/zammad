#!/bin/bash
#
# packager.io after script
#

PATH=$(pwd)/bin:$(pwd)/vendor/bundle/bin:$PATH

set -eux

# cleanup
script/build/cleanup.sh

# Build tools can leave world-writable files behind (e.g. npm sets its global config to 0666),
#   and the package keeps the modes. Symlinks are skipped, chmod would change their target.
find . ! -type l -perm -0002 -exec chmod o-w {} +
