#!/bin/sh
set -eu

if [ -z "${JWT_SECRET:-}" ]; then
    JWT_SECRET=$(node -p "require('crypto').randomBytes(32).toString('hex')")
    export JWT_SECRET
fi

exec node server.js
