#!/usr/bin/bash

set -eu

# Symlinks always have mode 0777, and a world-writable directory is fine with the sticky bit.
WORLD_WRITABLE=$(find /opt/zammad ! -type l -perm -0002 ! \( -type d -perm -1000 \) -printf '%M %p\n')

if [ -n "$WORLD_WRITABLE" ]; then
  echo "The installation contains world-writable entries:" >&2
  echo "$WORLD_WRITABLE" >&2
  exit 1
fi

echo "The installation contains no world-writable entries."
