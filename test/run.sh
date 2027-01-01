#!/usr/bin/env bash
# End-to-end test against the real macOS installer and pkgutil.
# shellcheck disable=SC2317,SC2329 # the predicates are called through check
source "$(dirname "$0")/lib.sh"

# add <name> <path below root_<name>>...
add()
{
  local name="$1" file
  shift
  for file in "$@"
  do
    mkdir -p "$(dirname "root_$name/$file")"
    echo "$name" > "root_$name/$file"
  done
}

failed=0
check()
{
  local message="$1"
  shift
  "$@" || { echo "FAIL: $message"; failed=1; }
}
gone() { [[ ! -e "$1" && ! -L "$1" ]]; }
kept() { [[ -e "$1" ]]; }
forgotten() { ! pkgutil --pkgs | grep -x "$1" >/dev/null; }
fails() { ! "$@"; }
remembered() { pkgutil --pkgs | grep -x "$1" >/dev/null; }

t="${target#/}"

add other "$t/shared"
# the identifier contains the tested one
add tested.extra "$t/shared_extra"
add tested "$t/own" "$t/shared" "$t/shared_extra" "$t/shared_relocated" \
  "$t/dir with space/a file" "$t/deep/er/file" "$t/used/file"
ln -s own "root_tested/$t/link"
ln -s /nonexistent "root_tested/$t/broken_link"
# same file, listed relative to another install location
add relocated "pkg_uninstaller_test/shared_relocated"
add custom "sub/file"
mkdir root_empty

build_root other
build_root tested.extra
build_root tested
build_root relocated /usr/local
build_root custom "$target/custom"
build_root empty

for name in other tested.extra relocated empty; do install_pkg "$name"; done
sudo "$repo/pkg-install" tested.pkg
sudo touch "$target/used/added_by_user"

# a file in the current directory with the same relative path must survive
add decoy "$t/own"

( cd root_decoy && sudo ../uninstall_tested_pkg.sh )

for path in own "dir with space" deep link broken_link used/file
do check "$path was not removed" gone "$target/$path"
done
for path in shared shared_extra shared_relocated used/added_by_user
do check "$path was removed" kept "$target/$path"
done
check "file in the current directory was removed" kept "root_decoy/$t/own"
check "receipt was not forgotten" forgotten com.example.tested

install_pkg custom
sudo "$repo/pkg-uninstall" com.example.custom
check "file in custom install location was not removed" gone "$target/custom/sub"
check "custom receipt was not forgotten" forgotten com.example.custom

check "unknown package did not fail" fails sudo "$repo/pkg-uninstall" com.example.unknown
check "unrelated receipt was forgotten" remembered com.example.other

# a file which can not be removed keeps the receipt and fails the generated uninstaller
# the package listed through /tmp shares a file listed through /private/tmp
tmp=/private/tmp/pkg_uninstaller_test
add via_tmp "shared_tmp"
add via_private "shared_tmp"
add stuck "$t/stuck" "$t/Case_Shared"
add other_case "$t/case_shared"
build_root via_tmp /tmp/pkg_uninstaller_test
build_root via_private "$tmp"
build_root stuck
build_root other_case
install_pkg via_private
install_pkg other_case

# pkg-wrapper, with names which need quoting
wrapper="$repo/pkg-wrapper"
sudo "$wrapper" before "it's stuck"
install_pkg stuck
install_pkg via_tmp
sudo "$wrapper" after "it's stuck" "$work/uninstall_stuck.sh"

sudo chflags uchg "$target/stuck"
check "uninstaller did not fail" fails sudo ./uninstall_stuck.sh
check "receipt forgotten although removal failed" remembered com.example.stuck
sudo chflags nouchg "$target/stuck"
check "retry failed" sudo "$repo/pkg-uninstall" com.example.stuck
check "file was not removed by the second run" gone "$target/stuck"
check "file differing only in case was removed" kept "$target/case_shared"
check "file shared through /tmp was removed" kept "$tmp/shared_tmp"
check "stuck receipt was not forgotten" forgotten com.example.stuck
check "via_tmp receipt was not forgotten" forgotten com.example.via_tmp

# when any listing fails nothing may be removed
add victim "$t/victim"
build_root victim
install_pkg victim
mkdir shim
cat > shim/pkgutil <<'SHIM'
#!/bin/bash
[[ " $* " == *" com.example.other "* ]] && exit 1
exec /usr/sbin/pkgutil "$@"
SHIM
chmod +x shim/pkgutil
check "failed listing did not fail" fails sudo env "PATH=$work/shim:$PATH" "$repo/pkg-uninstall" com.example.victim
check "file removed after a failed listing" kept "$target/victim"
check "receipt forgotten after a failed listing" remembered com.example.victim

exit "$failed"
