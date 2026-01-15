# claude_here

Run [Claude Code CLI](https://docs.anthropic.com/en/docs/claude-code) in a secure, isolated Docker container.

Inspired by [copilot_here](https://github.com/GordonBeeming/copilot_here) by Gordon Beeming.

## Features

- **Security Isolation**: Runs Claude Code in a Docker container, granting file system access **only** to your current working directory
- **Gitignore Filtering**: Automatically hides `.env` and other gitignored files from Claude (in git repos)
- **Cross-Platform**: Works on Windows (PowerShell), macOS, and Linux (Bash/Zsh)
- **YOLO Mode**: `claude_yolo` function auto-approves all tool usage for hands-free operation
- **Additional Mounts**: Mount extra directories as needed (read-only or read-write)

## Prerequisites

- [Docker](https://www.docker.com/get-started) installed and running
- A [Claude Max subscription](https://claude.ai) OR an [Anthropic API key](https://console.anthropic.com/)

## Quick Install

### Linux / macOS (Bash/Zsh)

```bash
source <(curl -fsSL https://github.com/calumjs/claude_here/releases/download/latest/install.sh)
```

### Windows (PowerShell)

```powershell
iex ([System.Text.Encoding]::UTF8.GetString((iwr -UseBasicParsing 'https://github.com/calumjs/claude_here/releases/download/latest/install.ps1').Content))
```

## Manual Installation

1. Clone this repository:
   ```bash
   git clone https://github.com/calumjs/claude_here.git
   cd claude_here
   ```

2. Build the Docker image:
   ```bash
   docker build -t claude_here:latest -f docker/Dockerfile .
   ```

3. Source the shell script:

   **Bash/Zsh:**
   ```bash
   source claude_here.sh
   ```

   **PowerShell:**
   ```powershell
   . .\claude_here.ps1
   ```

4. Run `claude_here` - on first run, a browser will open to authenticate with your Claude Max subscription.

## Usage

### Interactive Mode

Start an interactive Claude Code session in your current directory:

```bash
claude_here
```

### With a Prompt

Pass a prompt directly:

```bash
claude_here "explain this codebase"
```

### YOLO Mode

Auto-approve all tool usage (use with caution!):

```bash
claude_yolo "fix the failing tests"
```

### Additional Options

```
claude_here [OPTIONS] [PROMPT]

OPTIONS:
    -h, --help          Show help message
    -v, --version       Show version information
    --build             Build/rebuild the Docker image
    --update            Update claude_here scripts
    --mount PATH        Mount additional directory (read-only)
    --mount-rw PATH     Mount additional directory (read-write)
    --no-filter         Don't filter gitignored files (mount directory directly)
```

### Mounting Additional Directories

Mount extra directories for Claude to access:

```bash
# Read-only mount
claude_here --mount /path/to/shared/libs

# Read-write mount
claude_here --mount-rw /path/to/output
```

Mounted directories appear under `/mounts/` inside the container.

## Gitignore Filtering

**By default**, when running in a git repository, claude_here automatically hides gitignored files from Claude. This means:

- `.env` files with secrets are hidden
- `node_modules/` and other large ignored directories are excluded
- Any file matching patterns in `.gitignore` won't be visible

**How it works:**
1. Creates a temporary copy of your project (excluding gitignored files)
2. Mounts the filtered copy into the container
3. Syncs any changes back when you exit

**To disable filtering:**
```bash
claude_here --no-filter
```

**Note:** Filtering requires `rsync` on Linux/macOS. On Windows, it uses `git ls-files` which is available if you have git installed.

## Authentication

**Claude Max (OAuth)** - Default method. On first run, a browser opens to authenticate. Credentials are stored in `~/.claude/` and persist between sessions.

**API Key** - Alternatively, set `ANTHROPIC_API_KEY` environment variable:
```bash
export ANTHROPIC_API_KEY="sk-ant-..."
```

## Environment Variables

| Variable | Description |
|----------|-------------|
| `ANTHROPIC_API_KEY` | Your Anthropic API key (optional, uses OAuth by default) |
| `CLAUDE_HERE_DEBUG` | Set to `1` for debug output |
| `CLAUDE_HERE_IMAGE` | Custom Docker image name (default: `claude_here:latest`) |

## How It Works

1. The shell functions (`claude_here` / `claude_yolo`) launch a Docker container
2. Your current directory is mounted at `/work` inside the container
3. Your `~/.claude/` directory is mounted for OAuth credential persistence
4. Claude Code runs as the `node` user, able to read/write files in the mounted directory
5. When you exit, the container is automatically removed

## Security Considerations

- Claude Code only has access to directories you explicitly mount
- The container runs as a non-root user (`node`, UID 1000)
- The container is removed after each session (`--rm` flag)
- Network access is not restricted by default (Claude needs to reach the Anthropic API)

## Updating

Update to the latest version:

```bash
claude_here --update
```

Or rebuild the Docker image:

```bash
claude_here --build
```

## Troubleshooting

### OAuth browser doesn't open

If the OAuth browser window doesn't open automatically, Claude Code will display a URL - copy and paste it into your browser manually.

### "Docker is not running or not installed"

Ensure Docker Desktop (or Docker Engine) is running.

### Permission denied errors

Files are created as the `node` user (UID 1000) inside the container. If you experience permission issues, check that your user can run Docker commands without sudo.

### Image not found

Build the image manually:

```bash
docker build -t claude_here:latest -f docker/Dockerfile .
```

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

This project is licensed under the MIT License - see the [LICENSE](LICENSE) file for details.

## Acknowledgments

- [Gordon Beeming](https://github.com/GordonBeeming) for the original [copilot_here](https://github.com/GordonBeeming/copilot_here) project, which inspired this approach
- [Anthropic](https://www.anthropic.com/) for Claude Code

