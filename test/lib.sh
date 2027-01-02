# shellcheck shell=bash
# shellcheck disable=SC2034 # variables are used by the sourcing scripts
# Shared helpers, sourced by the test scripts.
# Needs passwordless sudo and installs packages: run it on a throwaway machine (CI).
set -euo pipefail
[[ -n "${CI:-}" ]] || { echo "Installs and removes packages, refusing to run outside CI (set CI=1)."; exit 1; }

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
target=/usr/local/pkg_uninstaller_test
cd "$work"

# build_root <name> [<install location>]: package whatever is in root_<name>
build_root()
{
  pkgbuild --quiet --root "root_$1" --identifier "com.example.$1" \
    --version 1 --install-location "${2:-/}" "$1.pkg"
}

install_pkg()
{
  sudo installer -pkg "$1.pkg" -target / >/dev/null
}
