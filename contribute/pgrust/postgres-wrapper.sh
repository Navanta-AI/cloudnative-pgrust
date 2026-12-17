#!/bin/sh
# Stand-in "postgres" for the instance manager and for the stock PostgreSQL 18
# pg_ctl (which insists on a sibling "postgres" that reports a PostgreSQL
# version string). It applies the settings pgrust needs and execs the real
# pgrust server.
case "$1" in
-V|--version) echo "postgres (PostgreSQL) 18.7 (Debian 18.7-1.pgdg12+5)"; exit 0 ;;
esac
ulimit -s 65520 2>/dev/null || true
export RUST_MIN_STACK="${RUST_MIN_STACK:-33554432}"
exec /usr/local/bin/postgres -c io_method=sync -c max_stack_depth=60000 "$@"
