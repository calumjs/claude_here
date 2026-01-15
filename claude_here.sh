#!/bin/bash
# claude_here shell functions
# Version: 2026.01.15
# Repository: https://github.com/calumjs/claude_here
# Inspired by: https://github.com/GordonBeeming/copilot_here

# Configuration
CLAUDE_HERE_VERSION="2026.01.15"
CLAUDE_HERE_IMAGE="${CLAUDE_HERE_IMAGE:-claude_here:latest}"
CLAUDE_HERE_RELEASE_URL="https://github.com/calumjs/claude_here/releases/download/latest"

# Ensure user bin directory is on PATH
if [ -d "$HOME/.local/bin" ]; then
  case ":$PATH:" in
    *":$HOME/.local/bin:"*) ;;
    *) export PATH="$HOME/.local/bin:$PATH" ;;
  esac
fi

# Debug logging function
__claude_debug() {
  if [ "$CLAUDE_HERE_DEBUG" = "1" ] || [ "$CLAUDE_HERE_DEBUG" = "true" ]; then
    echo "[DEBUG] $*" >&2
  fi
}

# Helper function to stop running containers with confirmation
__claude_stop_containers() {
  local running_containers
  running_containers=$(docker ps --filter "name=claude_here-" -q 2>/dev/null)

  if [ -n "$running_containers" ]; then
    echo "[WARNING] claude_here is currently running in Docker"
    printf "   Stop running containers to continue? [y/N]: "
    read -r response
    local lower_response
    lower_response=$(echo "$response" | tr '[:upper:]' '[:lower:]')
    if [ "$lower_response" = "y" ] || [ "$lower_response" = "yes" ]; then
      echo "[STOP] Stopping claude_here containers..."
      docker stop $running_containers 2>/dev/null
      echo "   [OK] Stopped"
      return 0
    else
      echo "[ERROR] Cannot continue while containers are running"
      return 1
    fi
  fi
  return 0
}

# Helper function to check if Docker image exists
__claude_image_exists() {
  docker images -q "$CLAUDE_HERE_IMAGE" 2>/dev/null | grep -q .
}

# Helper function to build the Docker image
__claude_build_image() {
  echo "[BUILD] Building claude_here Docker image..."

  # Look for Dockerfile in various locations
  local dockerfile_path=""
  local context_path=""

  if [ -f "./docker/Dockerfile" ]; then
    dockerfile_path="./docker/Dockerfile"
    context_path="."
  elif [ -f "$HOME/.claude_here/docker/Dockerfile" ]; then
    dockerfile_path="$HOME/.claude_here/docker/Dockerfile"
    context_path="$HOME/.claude_here"
  elif [ -f "${BASH_SOURCE[0]%/*}/docker/Dockerfile" ]; then
    dockerfile_path="${BASH_SOURCE[0]%/*}/docker/Dockerfile"
    context_path="${BASH_SOURCE[0]%/*}"
  fi

  if [ -n "$dockerfile_path" ]; then
    if docker build -t "$CLAUDE_HERE_IMAGE" -f "$dockerfile_path" "$context_path"; then
      echo "[OK] Image built successfully"
      return 0
    fi
  fi

  echo "[ERROR] Could not find Dockerfile. Please ensure docker/Dockerfile exists."
  return 1
}

# Helper function to get container name
__claude_container_name() {
  local timestamp
  timestamp=$(date +%Y%m%d-%H%M%S)
  local dir_name
  dir_name=$(basename "$(pwd)" | tr -cd '[:alnum:]')
  echo "claude_here-${dir_name}-${timestamp}"
}

# Helper function to update shell profile with marker blocks
__claude_update_profile() {
  local profile_path="$1"
  local profile_name="$2"
  local script_path="$HOME/.claude_here.sh"

  # Create profile if it doesn't exist
  if [ ! -f "$profile_path" ]; then
    touch "$profile_path"
  fi

  local marker_start="# >>> claude_here >>>"
  local marker_end="# <<< claude_here <<<"
  local temp_file
  temp_file=$(mktemp)

  # Check if marker block exists
  if grep -qF "$marker_start" "$profile_path" 2>/dev/null; then
    # Remove the entire marker block and rebuild fresh
    awk -v start="$marker_start" -v end="$marker_end" '
      BEGIN { in_block=0 }
      $0 ~ start { in_block=1; next }
      $0 ~ end { in_block=0; next }
      !in_block && $0 !~ /claude_here\.sh/ { print }
    ' "$profile_path" > "$temp_file"
  else
    # No markers - remove rogue entries
    grep -v "claude_here.sh" "$profile_path" > "$temp_file" 2>/dev/null || cat "$profile_path" > "$temp_file" 2>/dev/null || true
  fi

  # Add fresh marker block
  cat >> "$temp_file" << EOF

$marker_start
if [ -f "$script_path" ]; then
  source "$script_path"
fi
$marker_end
EOF

  mv "$temp_file" "$profile_path"
  echo "   [OK] $profile_name"
}

# Update function
__claude_update() {
  echo "[RELOAD] Updating claude_here..."

  # Check and stop running containers
  if ! __claude_stop_containers; then
    return 1
  fi

  # Download fresh shell script
  echo ""
  echo "[INSTALL] Downloading latest shell script..."
  local script_path="$HOME/.claude_here.sh"
  local tmp_script
  tmp_script="$(mktemp)"

  if curl -fsSL "${CLAUDE_HERE_RELEASE_URL}/claude_here.sh" -o "$tmp_script" 2>/dev/null; then
    if cat "$tmp_script" > "$script_path" 2>/dev/null; then
      rm -f "$tmp_script"

      # Update shell profiles with marker blocks
      echo ""
      echo "[PROFILE] Updating shell profiles..."
      __claude_update_profile "$HOME/.bashrc" "bash (.bashrc)"
      __claude_update_profile "$HOME/.zshrc" "zsh (.zshrc)"
      echo "[OK] Profiles updated"

      echo "[OK] Update complete! Reloading shell functions..."
      # shellcheck disable=SC1090
      source "$script_path"
      echo ""
      echo "[VERSION] Script: $CLAUDE_HERE_VERSION"
      echo ""
    else
      rm -f "$tmp_script"
      echo "[WARNING] Could not write updated shell script to: $script_path"
    fi
  else
    rm -f "$tmp_script"
    echo "[WARNING] Could not download shell script"
  fi
  return 0
}

# Check if we're in a git repository
__claude_is_git_repo() {
  git rev-parse --git-dir >/dev/null 2>&1
}

# Create filtered copy of directory (excluding gitignored files)
__claude_create_filtered_copy() {
  local src="$1"
  local dest="$2"

  mkdir -p "$dest"

  # Use rsync with gitignore filter
  # --filter=':- .gitignore' tells rsync to read .gitignore and exclude matching files
  rsync -a \
    --filter=':- .gitignore' \
    --exclude='.git' \
    "$src/" "$dest/"
}

# Sync changes back from filtered copy to original
__claude_sync_back() {
  local src="$1"
  local dest="$2"

  # Sync back, but don't delete files in dest that don't exist in src
  # (those are the gitignored files we intentionally excluded)
  rsync -a \
    --exclude='.git' \
    "$src/" "$dest/"
}

# Show help message
__claude_show_help() {
  cat << 'EOF'
claude_here - Run Claude Code CLI in a secure Docker container

USAGE:
    claude_here [OPTIONS] [PROMPT]
    claude_yolo [OPTIONS] [PROMPT]    # Auto-approves all tool usage

OPTIONS:
    -h, --help          Show this help message
    -v, --version       Show version information
    --build             Build/rebuild the Docker image
    --update            Update claude_here scripts
    --mount PATH        Mount additional directory (read-only)
    --mount-rw PATH     Mount additional directory (read-write)
    --no-filter         Don't filter gitignored files (mount directory directly)

SECURITY:
    By default, in git repositories, gitignored files (like .env) are
    automatically hidden from Claude. Use --no-filter to disable this.

AUTHENTICATION:
    Uses OAuth with Claude Max subscription by default.
    On first run, a browser will open to authenticate.
    Alternatively, set ANTHROPIC_API_KEY for API access.

ENVIRONMENT VARIABLES:
    ANTHROPIC_API_KEY   Your Anthropic API key (optional)
    CLAUDE_HERE_DEBUG   Set to '1' for debug output

EXAMPLES:
    claude_here                     # Start interactive session (gitignored files hidden)
    claude_here 'explain this code'
    claude_here --no-filter         # Include all files, even gitignored
    claude_yolo 'fix the tests'    # Auto-approve all actions
EOF
}

# Main function to run Claude Code in Docker
claude_here() {
  __claude_debug "=== claude_here called with args: $*"

  # Parse arguments
  local extra_mounts=()
  local claude_args=()
  local yolo_mode=false
  local no_filter=false

  # Check for special first argument (YOLO flag from claude_yolo)
  if [ "$1" = "__YOLO_MODE__" ]; then
    yolo_mode=true
    shift
  fi

  while [ $# -gt 0 ]; do
    case "$1" in
      --update|-u|--upgrade)
        __claude_update
        return $?
        ;;
      --build)
        __claude_build_image
        return $?
        ;;
      --version|-v)
        echo "claude_here version $CLAUDE_HERE_VERSION"
        return 0
        ;;
      --help|-h)
        __claude_show_help
        return 0
        ;;
      --no-filter)
        no_filter=true
        shift
        ;;
      --mount)
        if [ -n "$2" ]; then
          local mount_name
          mount_name=$(basename "$2")
          extra_mounts+=("-v" "$2:/mounts/$mount_name:ro")
          shift 2
        else
          echo "[ERROR] --mount requires a path argument"
          return 1
        fi
        ;;
      --mount-rw)
        if [ -n "$2" ]; then
          local mount_name
          mount_name=$(basename "$2")
          extra_mounts+=("-v" "$2:/mounts/$mount_name:rw")
          shift 2
        else
          echo "[ERROR] --mount-rw requires a path argument"
          return 1
        fi
        ;;
      *)
        claude_args+=("$1")
        shift
        ;;
    esac
  done

  # Note: ANTHROPIC_API_KEY is optional - Claude Code can use OAuth with Claude Max subscription

  # Check if Docker is available
  if ! docker version >/dev/null 2>&1; then
    echo "[ERROR] Docker is not running or not installed"
    return 1
  fi

  # Check if image exists, build if not
  if ! __claude_image_exists; then
    echo "[INFO] Docker image not found. Building..."
    if ! __claude_build_image; then
      return 1
    fi
  fi

  # Get current directory for mounting
  local current_dir
  current_dir=$(pwd)

  # Determine working directory (filtered copy or direct mount)
  local work_dir="$current_dir"
  local temp_dir=""
  local use_filtered=false

  if [ "$no_filter" = false ] && __claude_is_git_repo; then
    # Check if rsync is available
    if command -v rsync >/dev/null 2>&1; then
      temp_dir=$(mktemp -d)
      echo "[FILTER] Git repo detected - filtering out gitignored files..."
      __claude_create_filtered_copy "$current_dir" "$temp_dir"
      work_dir="$temp_dir"
      use_filtered=true
      echo "[FILTER] Working in filtered copy. Changes will sync back on exit."
    else
      echo "[WARNING] rsync not found - mounting directory directly (gitignored files will be visible)"
    fi
  fi

  # Build Docker arguments
  local container_name
  container_name=$(__claude_container_name)

  # Ensure Claude config directory exists for OAuth persistence
  local claude_config_dir="$HOME/.claude"
  local claude_json_file="$HOME/.claude.json"
  mkdir -p "$claude_config_dir"

  local docker_args=(
    "run" "--rm" "-it"
    "--name" "$container_name"
    "-v" "$work_dir:/work"
    "-v" "$claude_config_dir:/home/node/.claude"
    "-w" "/work"
  )

  # Mount .claude.json if it exists
  if [ -f "$claude_json_file" ]; then
    docker_args+=("-v" "$claude_json_file:/home/node/.claude.json")
  fi

  # Only pass API key if set (OAuth is used otherwise)
  if [ -n "$ANTHROPIC_API_KEY" ]; then
    docker_args+=("-e" "ANTHROPIC_API_KEY=$ANTHROPIC_API_KEY")
  fi

  # Add extra mounts
  if [ ${#extra_mounts[@]} -gt 0 ]; then
    docker_args+=("${extra_mounts[@]}")
  fi

  # Add image name
  docker_args+=("$CLAUDE_HERE_IMAGE")

  # Add YOLO mode flag if enabled
  if [ "$yolo_mode" = true ]; then
    docker_args+=("--dangerously-skip-permissions")
  fi

  # Add remaining Claude arguments
  if [ ${#claude_args[@]} -gt 0 ]; then
    docker_args+=("${claude_args[@]}")
  fi

  __claude_debug "Docker command: docker ${docker_args[*]}"

  # Run the container
  docker "${docker_args[@]}"
  local exit_code=$?
  __claude_debug "Container exited with code: $exit_code"

  # Sync changes back if we used a filtered copy
  if [ "$use_filtered" = true ] && [ -n "$temp_dir" ]; then
    echo "[SYNC] Syncing changes back to original directory..."
    __claude_sync_back "$temp_dir" "$current_dir"
    rm -rf "$temp_dir"
    echo "[SYNC] Done."
  fi

  return $exit_code
}

# YOLO Mode: Auto-approves all tool usage
claude_yolo() {
  __claude_debug "=== claude_yolo called with args: $*"
  claude_here "__YOLO_MODE__" "$@"
}
