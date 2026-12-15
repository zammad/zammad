#!/usr/bin/bash

set -eu

# The SLE BCI repository of SLES 15 lacks imlib2, so openSUSE Leap 15.6 fills the gap. Its lower priority
#   keeps redis resolving to valkey-compat-redis from SLE, as on a real SLES 15 SP7. SLES 16 needs no fallback.
if [[ "${DISTRIBUTION_VERSION}" == 15.* ]]; then
  zypper --non-interactive --gpg-auto-import-keys addrepo --priority 150 \
    https://download.opensuse.org/distribution/leap/15.6/repo/oss/ leap-oss
fi

zypper --gpg-auto-import-keys update -y

zypper install -y systemd

rpm --import https://artifacts.elastic.co/GPG-KEY-elasticsearch
echo "[elasticsearch-8.x]
name=Elasticsearch repository for 8.x packages
baseurl=https://artifacts.elastic.co/packages/8.x/yum
gpgcheck=1
gpgkey=https://artifacts.elastic.co/GPG-KEY-elasticsearch
enabled=1
autorefresh=1
type=rpm-md"| tee /etc/zypp/repos.d/elasticsearch-8.x.repo
zypper install -y elasticsearch

rpm --import https://go.packager.io/srv/rpm/zammad/zammad/gpg-key.asc

curl -o /etc/zypp/repos.d/zammad.repo \
  "https://go.packager.io/srv/zammad/zammad/${CI_COMMIT_REF_NAME}/installer/sles/${DISTRIBUTION_VERSION%%.*}.repo"

zypper update -y
zypper install -y --download-only zammad