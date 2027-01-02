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

# a directory replaced by a symbolic link leads to files of somebody else
add moved "$t/app/sub/file"
build_root moved
install_pkg moved
sudo rm -r "$target/app/sub"
sudo mkdir "$target/unrelated"
sudo touch "$target/unrelated/file"
sudo ln -s ../unrelated "$target/app/sub"
check "replaced directory was ignored" fails sudo "$repo/pkg-uninstall" com.example.moved
check "file behind a symbolic link was removed" kept "$target/unrelated/file"
check "symbolic link replacing a directory was removed" test -L "$target/app/sub"
check "receipt forgotten although files were skipped" remembered com.example.moved
sudo rm "$target/app/sub"
check "retry without the link failed" sudo "$repo/pkg-uninstall" com.example.moved
check "moved receipt was not forgotten" forgotten com.example.moved

# the same for the install location, which is not in the list of files
add relinked "file"
build_root relinked "$target/relinked"
install_pkg relinked
sudo rm -r "$target/relinked"
sudo ln -s unrelated "$target/relinked"
check "replaced install location was ignored" fails sudo "$repo/pkg-uninstall" com.example.relinked
check "file behind the install location link was removed" kept "$target/unrelated/file"
check "receipt forgotten for a replaced install location" remembered com.example.relinked

# a non ASCII name which is canonically the same as an ASCII one
add greek "$t/q"$'\xcd\xbe'
add semicolon "$t/q;"
build_root greek
build_root semicolon
install_pkg greek
install_pkg semicolon
sudo "$repo/pkg-uninstall" com.example.greek >/dev/null
check "file shared under an ASCII form was removed" kept "$target/q;"

# a directory replaced after the checks, sort runs between them and the removal
add raced "$t/raced/file"
build_root raced
install_pkg raced
sudo touch "$target/unrelated/file"
mkdir race_shim
cat > race_shim/sort <<SHIM
#!/bin/bash
/usr/bin/sort "\$@" || exit
[[ "\$1" != -r ]] || { rm -r "$target/raced" && ln -s unrelated "$target/raced"; }
SHIM
chmod +x race_shim/sort
check "directory replaced during removal was ignored" \
  fails sudo env "PATH=$work/race_shim:$PATH" "$repo/pkg-uninstall" com.example.raced
check "receipt forgotten after a replaced directory" remembered com.example.raced
check "file behind a link created during removal was removed" kept "$target/unrelated/file"

# the same with a link which leads nowhere
sudo rm "$target/raced"
sudo "$repo/pkg-uninstall" com.example.raced >/dev/null
install_pkg raced
sed 's/ln -s unrelated/ln -s nowhere/' race_shim/sort > race_shim/sort.new
cat race_shim/sort.new > race_shim/sort
check "dangling link created during removal was ignored" \
  fails sudo env "PATH=$work/race_shim:$PATH" "$repo/pkg-uninstall" com.example.raced
check "dangling link was removed" test -L "$target/raced"
check "receipt forgotten after a dangling link" remembered com.example.raced

# a directory which exists already with a different letter case
add recased "$t/recased/deep/file"
build_root recased
sudo mkdir "$target/ReCased"
install_pkg recased
sudo "$repo/pkg-uninstall" com.example.recased >/dev/null
check "file below a differently spelled directory was not removed" gone "$target/recased/deep"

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
