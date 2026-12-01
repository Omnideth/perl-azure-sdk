#!/usr/bin/env bash

set -euo pipefail

# XML::LibXML and Net::SSLeay compile against these system libraries.
if ! dpkg -s libxml2-dev libssl-dev zlib1g-dev >/dev/null 2>&1; then
    sudo_cmd=""
    [ "$(id -u)" -eq 0 ] || sudo_cmd="sudo"
    $sudo_cmd apt-get update
    $sudo_cmd apt-get install -y --no-install-recommends libxml2-dev libssl-dev zlib1g-dev pkg-config
fi

cd "$(dirname "$0")/.."

cpanm --notest PadWalker
cpanm --notest --installdeps .
