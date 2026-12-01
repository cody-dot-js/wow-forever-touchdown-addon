#!/bin/sh
# Builds the release zip: dist/Touchdown-<version>.zip, with one top folder
# `Touchdown` that holds only the files the game needs. Tests, tools, and docs
# stay out (see .gitattributes). The zip comes from the last commit, not from
# the working tree.
#
# Usage: tools/package.sh
set -eu

cd "$(dirname "$0")/.."
version=$(sed -n 's/^## Version: *//p' Touchdown.toc | tr -d '\r')
[ -n "$version" ] || { echo "No '## Version:' line in Touchdown.toc" >&2; exit 1; }

zip="dist/Touchdown-$version.zip"
mkdir -p dist
rm -f "$zip"
git archive --format=zip --prefix=Touchdown/ -o "$zip" HEAD

# Validate the zip: the exact file list, and each file the .toc loads.
expected="Touchdown/
Touchdown/Core.lua
Touchdown/Data.lua
Touchdown/LICENSE
Touchdown/README.md
Touchdown/Touchdown.lua
Touchdown/Touchdown.toc"
actual=$(unzip -Z1 "$zip" | LC_ALL=C sort)
if [ "$actual" != "$(printf '%s\n' "$expected" | LC_ALL=C sort)" ]; then
  echo "Unexpected files in $zip:" >&2
  echo "$actual" >&2
  exit 1
fi
for file in $(grep -v '^##' Touchdown.toc | tr -d '\r' | grep -v '^$'); do
  echo "$actual" | grep -qx "Touchdown/$file" || { echo "$file is in Touchdown.toc but not in $zip" >&2; exit 1; }
done

echo "$zip ($(wc -c < "$zip" | tr -d ' ') bytes)"
