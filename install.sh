#!/bin/sh
# Installs or updates Touchdown in a WoW Forever install.
# Usage: ./install.sh ["/path/to/World of Warcraft"]
set -eu

REPO="https://github.com/cody-dot-js/wow-forever-touchdown-addon.git"
WOW="${1:-/Applications/World of Warcraft}"
ADDONS="$WOW/_forever_/Interface/AddOns"

if [ ! -d "$WOW/_forever_" ]; then
  echo "No WoW Forever install at: $WOW/_forever_" >&2
  echo "Give the path of your World of Warcraft folder as the first argument." >&2
  exit 1
fi

mkdir -p "$ADDONS"
if [ -d "$ADDONS/Touchdown/.git" ]; then
  git -C "$ADDONS/Touchdown" pull --ff-only
elif [ -e "$ADDONS/Touchdown" ]; then
  echo "$ADDONS/Touchdown exists and is not a git clone. Move it away, then run this again." >&2
  exit 1
else
  git clone --depth 1 "$REPO" "$ADDONS/Touchdown"
fi
echo "Installed. Start the game, or type /reload, and enable Touchdown in the add-on list."
