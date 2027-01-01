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

sudo chflags schg "$target/stuck"
check "uninstaller did not fail" fails sudo ./uninstall_stuck.sh
check "receipt forgotten although removal failed" remembered com.example.stuck
sudo chflags noschg "$target/stuck"
check "retry failed" sudo "$repo/pkg-uninstall" com.example.stuck
check "file was not removed by the second run" gone "$target/stuck"
check "file differing only in case was removed" kept "$target/case_shared"
check "file shared through /tmp was removed" kept "$tmp/shared_tmp"
check "stuck receipt was not forgotten" forgotten com.example.stuck
check "via_tmp receipt was not forgotten" forgotten com.example.via_tmp

# an empty directory which can not be removed keeps the receipt
mkdir -p "root_stuck_dir/$t/stuck_dir"
build_root stuck_dir
install_pkg stuck_dir
sudo chflags schg "$target/stuck_dir"
check "directory removal failure was ignored" fails sudo "$repo/pkg-uninstall" com.example.stuck_dir
check "receipt forgotten although the directory remains" remembered com.example.stuck_dir
sudo chflags noschg "$target/stuck_dir"
check "directory retry failed" sudo "$repo/pkg-uninstall" com.example.stuck_dir
check "empty directory was not removed" gone "$target/stuck_dir"

# on a case sensitive volume different letter case means different files
hdiutil create -quiet -size 20m -fs "Case-sensitive APFS" -volname pkgcase case.dmg
hdiutil attach -quiet case.dmg
volume=/Volumes/pkgcase
sudo mkdir "$volume/root_cased" "$volume/root_cased_other"
sudo chown "$(id -u)" "$volume/root_cased" "$volume/root_cased_other"
echo a > "$volume/root_cased/Foo"
echo b > "$volume/root_cased/foo"
echo c > "$volume/root_cased/Bar"
echo d > "$volume/root_cased_other/bar"
for name in cased cased_other
do
  pkgbuild --quiet --root "$volume/root_$name" --identifier "com.example.$name" \
    --version 1 --install-location "$volume/installed" "$name.pkg"
  install_pkg "$name"
done
sudo "$repo/pkg-uninstall" com.example.cased
for file in Foo foo Bar
do check "$file was not removed from the case sensitive volume" gone "$volume/installed/$file"
done
check "bar of the other package was removed" kept "$volume/installed/bar"

# hard links which differ only in letter case
sudo mkdir "$volume/root_link_upper" "$volume/root_link_lower"
sudo chown "$(id -u)" "$volume/root_link_upper" "$volume/root_link_lower"
echo a > "$volume/root_link_upper/Link"
echo a > "$volume/root_link_lower/link"
for name in link_upper link_lower
do
  pkgbuild --quiet --root "$volume/root_$name" --identifier "com.example.$name" \
    --version 1 --install-location "$volume/linked" "$name.pkg"
  install_pkg "$name"
done
sudo ln -f "$volume/linked/Link" "$volume/linked/link"
sudo "$repo/pkg-uninstall" com.example.link_upper >/dev/null
check "Link was not removed" gone "$volume/linked/Link"
check "link of the other package was removed" kept "$volume/linked/link"

# an empty list of packages before installing is a valid one
mkdir empty_shim
cat > empty_shim/pkgutil <<'SHIM'
#!/bin/bash
exit 0
SHIM
chmod +x empty_shim/pkgutil
sudo env "PATH=$work/empty_shim:$PATH" "$repo/pkg-wrapper" before first
check "no uninstaller after an empty package list" \
  sudo "$repo/pkg-wrapper" after first "$work/uninstall_first.sh"

# a file shared through a symlinked directory
add direct "$t/real/through_link"
add linked "$t/linked/through_link"
build_root direct
build_root linked
install_pkg linked
sudo rm -r "$target/linked"
install_pkg direct
sudo ln -s real "$target/linked"
sudo "$repo/pkg-uninstall" com.example.direct >/dev/null
check "file shared through a symlinked directory was removed" kept "$target/real/through_link"

# a dangling link listed with different letter case
mkdir -p "root_upper/$t" "root_lower/$t"
ln -s /nonexistent "root_upper/$t/Dangling"
ln -s /nonexistent "root_lower/$t/dangling"
build_root upper
build_root lower
install_pkg upper
install_pkg lower
sudo "$repo/pkg-uninstall" com.example.upper >/dev/null
check "shared dangling link was removed" test -L "$target/dangling"

# the same non ASCII name in composed and decomposed Unicode form
add composed "$t/"$'caf\xc3\xa9'
add decomposed "$t/"$'cafe\xcc\x81'
build_root composed
build_root decomposed
install_pkg composed
install_pkg decomposed
sudo "$repo/pkg-uninstall" com.example.composed >/dev/null
check "file shared under another Unicode form was removed" kept "$target/"$'cafe\xcc\x81'

# a hard link is a separate entry, not a shared file
add hard_one "$t/hard/one"
add hard_two "$t/hard_other/two"
build_root hard_one
build_root hard_two
install_pkg hard_one
install_pkg hard_two
sudo ln -f "$target/hard/one" "$target/hard_other/two"
sudo "$repo/pkg-uninstall" com.example.hard_one >/dev/null
check "hard linked file was not removed" gone "$target/hard/one"
check "other hard link was removed" kept "$target/hard_other/two"

# hard links in one directory are separate entries too
add same_one "$t/same/"$'caf\xc3\xa9'
add same_two "$t/same/"$'r\xc3\xa9sum\xc3\xa9'
build_root same_one
build_root same_two
install_pkg same_one
install_pkg same_two
sudo ln -f "$target/same/"$'caf\xc3\xa9' "$target/same/"$'r\xc3\xa9sum\xc3\xa9'
sudo "$repo/pkg-uninstall" com.example.same_one >/dev/null
check "hard link next to another one was not removed" gone "$target/same/"$'caf\xc3\xa9'
check "other hard link in the directory was removed" kept "$target/same/"$'r\xc3\xa9sum\xc3\xa9'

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
