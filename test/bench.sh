#!/usr/bin/env bash
# Timing for https://github.com/mpapis/pkg_uninstaller/issues/1
source "$(dirname "$0")/lib.sh"

# A developer machine has many receipts; a fresh runner has few.
for i in $(seq 150)
do
  mkdir -p "root_filler$i$target/filler$i"
  touch "root_filler$i$target/filler$i/file"
  build_root "filler$i"
  install_pkg "filler$i"
done
echo "Installed packages: $(pkgutil --pkgs | wc -l)"

for size in 100 1000 5000
do
  mkdir -p "root_size$size$target/size$size"
  for i in $(seq "$size"); do touch "root_size$size$target/size$size/file$i"; done
  build_root "size$size"
  install_pkg "size$size"

  start=$SECONDS
  # From / so that the relative paths of the old code resolve too.
  ( cd / && sudo "$repo/pkg-uninstall" "com.example.size$size" ) >output || { tail -c 2000 output; exit 1; }
  seconds=$((SECONDS - start))

  left=$( { find "$target/size$size" -type f 2>/dev/null || true; } | wc -l | tr -d " ")
  echo "RESULT files=$size seconds=$seconds files_left=$left"
  [[ "$left" == 0 ]] || exit 1 # bash 3.2 set -e ignores [[ ]]
done
