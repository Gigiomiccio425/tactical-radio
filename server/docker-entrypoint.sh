#!/bin/sh
set -eu

DATA_DIR="${DATA_DIR:-/data}"
mkdir -p "$DATA_DIR"

if [ "$(id -u)" = "0" ]; then
  chown -R relay:relay "$DATA_DIR"
  exec gosu relay "$@"
fi

exec "$@"
