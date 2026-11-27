#!/usr/bin/env bash
set -u

RAW_BASE="https://raw.githubusercontent.com/CJSloth/labpowerscript/refs/heads/main/lab_power/Linux"
WORK_DIR="$HOME/labpower-setup"
FORWARD_ARGS=("$@")

mkdir -p "$WORK_DIR"
cd "$WORK_DIR" || exit 1

if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then
    sudo apt-get update -qq >/dev/null 2>&1 && sudo apt-get install -y curl >/dev/null 2>&1 || true
  fi
fi

download_file() {
  local name="$1"
  local dest="$WORK_DIR/$name"
  local url="$RAW_BASE/$name"

  if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$url" -o "$dest" 2>/dev/null && return 0
  fi
  if command -v wget >/dev/null 2>&1; then
    wget -qO "$dest" "$url" 2>/dev/null && return 0
  fi
  [ -f "$dest" ] && return 0
  return 1
}

download_file "listener.py" || {
  echo "Error: Could not fetch listener.py from GitHub and no local copy exists."
  exit 1
}

download_file "setup.sh" || {
  echo "Error: Could not fetch setup.sh from GitHub and no local copy exists."
  exit 1
}

sed -i 's/\r$//' "$WORK_DIR/listener.py" "$WORK_DIR/setup.sh" 2>/dev/null || true
chmod +x "$WORK_DIR/setup.sh"

sudo "$WORK_DIR/setup.sh" "${FORWARD_ARGS[@]}"
