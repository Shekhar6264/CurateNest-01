#!/bin/sh
set -eu
# The tutorial uses a Linux x64 Jenkins container without a system Node install.
version=v22.24.0
archive="node-$version-linux-x64.tar.gz"
checksum=041b90ba23e6cdf953295aa9eb437e4eba1e161eb492d52b63c1860ae428a463
if [ ! -f "$archive" ] || ! echo "$checksum  $archive" | sha256sum -c -; then
    curl -fsSL --retry 3 "https://nodejs.org/dist/$version/$archive" -o "$archive"
    echo "$checksum  $archive" | sha256sum -c -
fi
mkdir -p .ci-node
tar -xzf "$archive" -C .ci-node --strip-components=1
.ci-node/bin/node --version
