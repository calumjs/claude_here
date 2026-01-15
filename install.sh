#!/bin/bash
# Bash/Zsh Install Script for claude_here
# Downloads the script and sets up shell integration

set -e

RELEASE_URL="https://github.com/calumjs/claude_here/releases/download/latest"

# Download the main script
SCRIPT_PATH="$HOME/.claude_here.sh"
echo "[DOWNLOAD] Downloading claude_here.sh..."
if ! curl -fsSL "${RELEASE_URL}/claude_here.sh" -o "$SCRIPT_PATH"; then
  echo "[ERROR] Failed to download claude_here.sh" >&2
  exit 1
fi
echo "[OK] Downloaded to: $SCRIPT_PATH"

# Source the script to load functions
echo "[RELOAD] Loading claude_here functions..."
# shellcheck disable=SC1090
if ! source "$SCRIPT_PATH"; then
  echo "[ERROR] Failed to load claude_here functions" >&2
  exit 1
fi

# Set up Docker files
echo ""
echo "[SETUP] Setting up Docker files..."
DOCKER_DIR="$HOME/.claude_here/docker"
mkdir -p "$DOCKER_DIR"

# Download Dockerfile
if curl -fsSL "${RELEASE_URL}/docker/Dockerfile" -o "$DOCKER_DIR/Dockerfile" 2>/dev/null; then
  echo "[OK] Downloaded Dockerfile"
else
  echo "[WARNING] Could not download Dockerfile - you may need to build manually"
fi

# Update shell profiles
echo ""
echo "[PROFILE] Updating shell profiles..."

update_profile() {
  local profile_path="$1"
  local profile_name="$2"
  local script_path="$HOME/.claude_here.sh"

  if [ ! -f "$profile_path" ]; then
    touch "$profile_path"
  fi

  local marker_start="# >>> claude_here >>>"
  local marker_end="# <<< claude_here <<<"

  # Check if already installed
  if grep -qF "$marker_start" "$profile_path" 2>/dev/null; then
    echo "   [OK] $profile_name (already configured)"
    return
  fi

  # Add marker block
  cat >> "$profile_path" << EOF

$marker_start
if [ -f "$script_path" ]; then
  source "$script_path"
fi
$marker_end
EOF

  echo "   [OK] $profile_name"
}

update_profile "$HOME/.bashrc" "bash (.bashrc)"
update_profile "$HOME/.zshrc" "zsh (.zshrc)"

echo ""
echo "[OK] Installation complete!"
if [ -n "$CLAUDE_HERE_VERSION" ]; then
  echo "   Loaded version: $CLAUDE_HERE_VERSION"
fi
echo ""
echo "[WARNING] Please restart your shell or run:"
CURRENT_SHELL=$(basename "$SHELL")
case "$CURRENT_SHELL" in
  zsh)
    echo "   source ~/.zshrc"
    ;;
  bash)
    echo "   source ~/.bashrc"
    ;;
  *)
    echo "   source ~/.${CURRENT_SHELL}rc"
    ;;
esac
echo ""
echo "Then try: claude_here --help"
echo ""
echo "[INFO] On first run, a browser will open to authenticate with your Claude Max subscription."
