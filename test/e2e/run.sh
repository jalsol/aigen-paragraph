#!/usr/bin/env bash
set -eu

case "${1:-}" in
  --under-display)
    export GDK_BACKEND=x11
    export GTK_MODULES=gail:atk-bridge
    export AT_SPI_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"
    export NO_AT_BRIDGE=0
    registry_program=$(command -v at-spi2-registryd || true)
    if [[ -z "$registry_program" ]]; then
      for candidate in /usr/lib/at-spi2-registryd /usr/libexec/at-spi2-registryd /usr/lib/at-spi2-core/at-spi2-registryd; do
        if [[ -x "$candidate" ]]; then
          registry_program="$candidate"
          break
        fi
      done
    fi
    if [[ -z "$registry_program" ]]; then
      echo 'The desktop tests require at-spi2-registryd.' >&2
      exit 1
    fi
    "$registry_program" &
    registry=$!
    trap 'kill "$registry" 2>/dev/null || true' EXIT
    "${PARAGRAPH_TEST_PYTHON:-/usr/bin/python3}" desktop.py "$2"
    ;;
  *)
    exec xvfb-run -a -s '-screen 0 1280x900x24' dbus-run-session -- bash "$0" --under-display "$1"
    ;;
esac
