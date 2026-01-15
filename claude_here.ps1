# claude_here PowerShell functions
# Version: 2026.01.15
# Repository: https://github.com/calumjs/claude_here
# Inspired by: https://github.com/GordonBeeming/copilot_here

# Set console output encoding to UTF-8 for Unicode character support
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# Configuration
$script:ClaudeHereHome = if ($env:USERPROFILE) {
    $env:USERPROFILE
} elseif ($env:HOME) {
    $env:HOME
} else {
    [Environment]::GetFolderPath('UserProfile')
}

$script:ClaudeHereScriptPath = Join-Path $script:ClaudeHereHome ".claude_here.ps1"
$script:ClaudeHereVersion = "2026.01.15"
$script:ClaudeHereImage = "claude_here:latest"
$script:ClaudeHereReleaseUrl = "https://github.com/calumjs/claude_here/releases/download/latest"

# Debug logging function
function Write-ClaudeDebug {
    param([string]$Message)
    if ($env:CLAUDE_HERE_DEBUG -eq "1" -or $env:CLAUDE_HERE_DEBUG -eq "true") {
        Write-Host "[DEBUG] $Message" -ForegroundColor DarkGray
    }
}

# Helper function to stop running containers with confirmation
function Stop-ClaudeContainers {
    $runningContainers = docker ps --filter "name=claude_here-" -q 2>&1 | Out-Null; if ($LASTEXITCODE -eq 0) { docker ps --filter "name=claude_here-" -q }

    if ($runningContainers) {
        Write-Host "[WARNING] claude_here is currently running in Docker" -ForegroundColor Yellow
        $response = Read-Host "   Stop running containers to continue? [y/N]"
        if ($response -match '^[yY]') {
            Write-Host "[STOP] Stopping claude_here containers..."
            docker stop $runningContainers 2>&1 | Out-Null
            Write-Host "   [OK] Stopped"
            return $true
        } else {
            Write-Host "[ERROR] Cannot continue while containers are running" -ForegroundColor Red
            return $false
        }
    }
    return $true
}

# Helper function to check if Docker image exists
function Test-ClaudeHereImage {
    $imageExists = docker images -q $script:ClaudeHereImage 2>$null
    return [bool]$imageExists
}

# Helper function to build or pull the Docker image
function Build-ClaudeHereImage {
    Write-Host "[BUILD] Building claude_here Docker image..."

    # Check if we have a local Dockerfile
    $dockerfilePath = Join-Path $PSScriptRoot "docker\Dockerfile"
    if (-not (Test-Path $dockerfilePath)) {
        # Try the home directory
        $dockerfilePath = Join-Path $script:ClaudeHereHome ".claude_here\docker\Dockerfile"
    }

    if (Test-Path $dockerfilePath) {
        $contextPath = Split-Path (Split-Path $dockerfilePath)
        docker build -t $script:ClaudeHereImage -f $dockerfilePath $contextPath
        if ($LASTEXITCODE -eq 0) {
            Write-Host "[OK] Image built successfully"
            return $true
        }
    }

    Write-Host "[ERROR] Could not find Dockerfile. Please ensure docker/Dockerfile exists." -ForegroundColor Red
    return $false
}

# Helper function for Docker path - just return as-is on Windows
# Docker Desktop handles Windows paths natively
function ConvertTo-DockerPath {
    param([string]$Path)
    return $Path
}

# Helper function to get container name
function Get-ContainerName {
    $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
    $dirName = (Get-Item -Path (Get-Location)).Name -replace '[^a-zA-Z0-9]', ''
    return "claude_here-$dirName-$timestamp"
}

# Check if we're in a git repository
function Test-GitRepo {
    $null = git rev-parse --git-dir 2>&1
    return $LASTEXITCODE -eq 0
}

# Create filtered copy of directory (excluding gitignored files)
function New-FilteredCopy {
    param(
        [string]$Source,
        [string]$Destination
    )

    # Create destination directory
    New-Item -ItemType Directory -Path $Destination -Force | Out-Null

    # Get list of tracked files and untracked non-ignored files
    Push-Location $Source
    try {
        $trackedFiles = git ls-files 2>$null
        $untrackedFiles = git ls-files -o --exclude-standard 2>$null

        $allFiles = @()
        if ($trackedFiles) { $allFiles += $trackedFiles }
        if ($untrackedFiles) { $allFiles += $untrackedFiles }

        foreach ($file in $allFiles) {
            if ([string]::IsNullOrWhiteSpace($file)) { continue }

            $sourcePath = Join-Path $Source $file
            $destPath = Join-Path $Destination $file

            if (Test-Path $sourcePath -PathType Leaf) {
                $destDir = Split-Path $destPath -Parent
                if (-not (Test-Path $destDir)) {
                    New-Item -ItemType Directory -Path $destDir -Force | Out-Null
                }
                Copy-Item -Path $sourcePath -Destination $destPath -Force
            }
        }
    } finally {
        Pop-Location
    }
}

# Sync changes back from filtered copy to original
function Sync-FilteredCopy {
    param(
        [string]$Source,
        [string]$Destination
    )

    # Copy all files from temp back to original (excluding .git)
    Get-ChildItem -Path $Source -Recurse -File | ForEach-Object {
        $relativePath = $_.FullName.Substring($Source.Length + 1)
        $destPath = Join-Path $Destination $relativePath
        $destDir = Split-Path $destPath -Parent

        if (-not (Test-Path $destDir)) {
            New-Item -ItemType Directory -Path $destDir -Force | Out-Null
        }
        Copy-Item -Path $_.FullName -Destination $destPath -Force
    }
}

# Helper function to update profile with marker blocks
function Update-ProfileWithMarkers {
    param([string]$ProfilePath)

    # Create profile directory if needed
    $profileDir = Split-Path $ProfilePath
    if (-not (Test-Path $profileDir)) {
        New-Item -ItemType Directory -Path $profileDir -Force | Out-Null
    }

    # Create profile if it doesn't exist
    if (-not (Test-Path $ProfilePath)) {
        New-Item -ItemType File -Path $ProfilePath -Force | Out-Null
    }

    $markerStart = "# >>> claude_here >>>"
    $markerEnd = "# <<< claude_here <<<"

    $profileContent = Get-Content $ProfilePath -Raw -ErrorAction SilentlyContinue
    if ([string]::IsNullOrEmpty($profileContent)) {
        $profileContent = ""
    }

    # Remove old marker block and rebuild fresh
    if ($profileContent.Contains($markerStart)) {
        $startIndex = $profileContent.IndexOf($markerStart)
        $endIndex = $profileContent.IndexOf($markerEnd, $startIndex)
        if ($endIndex -gt $startIndex) {
            $endIndex += $markerEnd.Length
            $beforeBlock = $profileContent.Substring(0, $startIndex)
            $afterBlock = if ($endIndex -lt $profileContent.Length) { $profileContent.Substring($endIndex) } else { "" }

            # Remove rogue entries
            $beforeBlock = $beforeBlock -replace '(?m)^.*claude_here\.ps1.*$[\r\n]*', ''
            $afterBlock = $afterBlock -replace '(?m)^.*claude_here\.ps1.*$[\r\n]*', ''

            $profileContent = $beforeBlock.TrimEnd()
        } else {
            # Malformed markers
            $profileContent = $profileContent -replace '(?m)^.*claude_here.*$[\r\n]*', ''
            $profileContent = $profileContent.TrimEnd()
        }
    } else {
        # No markers - remove rogue entries
        $profileContent = $profileContent -replace '(?m)^.*claude_here\.ps1.*$[\r\n]*', ''
        $profileContent = $profileContent.TrimEnd()
    }

    # Add fresh marker block
    $scriptPath = $script:ClaudeHereScriptPath
    $scriptPathEscaped = $scriptPath.Replace("'", "''")

    $block = "`n`n$markerStart`nif (Test-Path '$scriptPathEscaped') {`n    . '$scriptPathEscaped'`n}`n$markerEnd`n"

    $profileContent = $profileContent + $block
    Set-Content -Path $ProfilePath -Value $profileContent.TrimStart()
    Write-Host "   [OK] $(Split-Path $ProfilePath -Leaf)" -ForegroundColor Gray
}

# Update function
function Update-ClaudeHere {
    Write-Host "[RELOAD] Updating claude_here..."

    # Check and stop running containers
    if (-not (Stop-ClaudeContainers)) {
        return $false
    }

    # Download fresh PowerShell script
    Write-Host ""
    Write-Host "[INSTALL] Downloading latest PowerShell script..."
    try {
        Invoke-WebRequest -Uri "$script:ClaudeHereReleaseUrl/claude_here.ps1" -UseBasicParsing -OutFile $script:ClaudeHereScriptPath

        # Update PowerShell profiles with marker blocks
        Write-Host ""
        Write-Host "[PROFILE] Updating PowerShell profiles..."

        $pwshProfile = "$env:USERPROFILE\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"
        Update-ProfileWithMarkers -ProfilePath $pwshProfile

        $winPsProfile = "$env:USERPROFILE\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1"
        Update-ProfileWithMarkers -ProfilePath $winPsProfile

        Write-Host "[OK] Profiles updated"
        Write-Host "[OK] Update complete! Reloading PowerShell functions..."
        $null = . $script:ClaudeHereScriptPath
        Write-Host ""
        Write-Host "[VERSION] Script: $script:ClaudeHereVersion" -ForegroundColor Cyan
        Write-Host ""
    } catch {
        Write-Host ""
        Write-Host "[WARNING] Could not auto-update PowerShell script/profiles." -ForegroundColor Yellow
        Write-Host "   Or restart your terminal." -ForegroundColor Yellow
    }
    return $true
}

# Check if argument is an update command
function Test-UpdateArg {
    param([string]$Arg)
    $updateArgs = @("--update", "-u", "--upgrade")
    return $updateArgs -contains $Arg
}

# Main function to run Claude Code in Docker
function claude_here {
    $Arguments = @($args)

    Write-ClaudeDebug "=== claude_here called with args: $Arguments"

    # Handle --update before anything else
    if ($Arguments | Where-Object { Test-UpdateArg $_ } | Select-Object -First 1) {
        Write-ClaudeDebug "Update argument detected"
        Update-ClaudeHere
        return
    }

    # Handle --build to rebuild the image
    if ($Arguments -contains "--build") {
        Build-ClaudeHereImage
        return
    }

    # Handle --version
    if ($Arguments -contains "--version" -or $Arguments -contains "-v") {
        Write-Host "claude_here version $script:ClaudeHereVersion"
        return
    }

    # Handle --help
    if ($Arguments -contains "--help" -or $Arguments -contains "-h") {
        Write-Host "claude_here - Run Claude Code CLI in a secure Docker container"
        Write-Host ""
        Write-Host "USAGE:"
        Write-Host "    claude_here [OPTIONS] [PROMPT]"
        Write-Host "    claude_yolo [OPTIONS] [PROMPT]    # Auto-approves all tool usage"
        Write-Host ""
        Write-Host "OPTIONS:"
        Write-Host "    -h, --help          Show this help message"
        Write-Host "    -v, --version       Show version information"
        Write-Host "    --build             Build/rebuild the Docker image"
        Write-Host "    --update            Update claude_here scripts"
        Write-Host "    --mount PATH        Mount additional directory (read-only)"
        Write-Host "    --mount-rw PATH     Mount additional directory (read-write)"
        Write-Host "    --no-filter         Don't filter gitignored files (mount directory directly)"
        Write-Host ""
        Write-Host "SECURITY:"
        Write-Host "    By default, in git repositories, gitignored files (like .env) are"
        Write-Host "    automatically hidden from Claude. Use --no-filter to disable this."
        Write-Host ""
        Write-Host "AUTHENTICATION:"
        Write-Host "    Uses OAuth with Claude Max subscription by default."
        Write-Host "    On first run, a browser will open to authenticate."
        Write-Host "    Alternatively, set ANTHROPIC_API_KEY for API access."
        Write-Host ""
        Write-Host "ENVIRONMENT VARIABLES:"
        Write-Host "    ANTHROPIC_API_KEY   Your Anthropic API key (optional)"
        Write-Host "    CLAUDE_HERE_DEBUG   Set to '1' for debug output"
        Write-Host ""
        Write-Host "EXAMPLES:"
        Write-Host "    claude_here                     # Start interactive session"
        Write-Host "    claude_here 'explain this code'"
        Write-Host "    claude_yolo 'fix the tests'    # Auto-approve all actions"
        Write-Host ""
        return
    }

    # Check for --no-filter flag
    $noFilter = $Arguments -contains "--no-filter"
    $Arguments = $Arguments | Where-Object { $_ -ne "--no-filter" }

    # Note: ANTHROPIC_API_KEY is optional - Claude Code can use OAuth with Claude Max subscription

    # Check if Docker is available
    $dockerCheck = docker version 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[ERROR] Docker is not running or not installed" -ForegroundColor Red
        return
    }

    # Check if image exists, build if not
    if (-not (Test-ClaudeHereImage)) {
        Write-Host "[INFO] Docker image not found. Building..."
        if (-not (Build-ClaudeHereImage)) {
            return
        }
    }

    # Get current directory for mounting
    $currentDir = (Get-Location).Path


    # Determine working directory (filtered copy or direct mount)
    $workDir = $currentDir
    $tempDir = $null
    $useFiltered = $false

    if (-not $noFilter -and (Test-GitRepo)) {
        $tempDir = Join-Path ([System.IO.Path]::GetTempPath()) "claude_here_$(Get-Date -Format 'yyyyMMddHHmmss')"
        Write-Host "[FILTER] Git repo detected - filtering out gitignored files..."
        New-FilteredCopy -Source $currentDir -Destination $tempDir
        $workDir = $tempDir
        $useFiltered = $true
        Write-Host "[FILTER] Working in filtered copy. Changes will sync back on exit."
    }

    $dockerDir = ConvertTo-DockerPath $workDir

    # Build Docker arguments
    $containerName = Get-ContainerName

    # Get Claude config directory for OAuth persistence
    $claudeConfigDir = Join-Path $env:USERPROFILE ".claude"
    if (-not (Test-Path $claudeConfigDir)) {
        New-Item -ItemType Directory -Path $claudeConfigDir -Force | Out-Null
    }

    # Parse additional mounts and remaining args
    $extraMounts = @()
    $remainingArgs = @()
    $i = 0
    while ($i -lt $Arguments.Count) {
        $arg = $Arguments[$i]
        if ($arg -eq "--mount" -and $i + 1 -lt $Arguments.Count) {
            $mountPath = $Arguments[$i + 1]
            $mountName = Split-Path $mountPath -Leaf
            $extraMounts += "-v"
            $extraMounts += "${mountPath}:/mounts/${mountName}:ro"
            $i += 2
        } elseif ($arg -eq "--mount-rw" -and $i + 1 -lt $Arguments.Count) {
            $mountPath = $Arguments[$i + 1]
            $mountName = Split-Path $mountPath -Leaf
            $extraMounts += "-v"
            $extraMounts += "${mountPath}:/mounts/${mountName}:rw"
            $i += 2
        } else {
            $remainingArgs += $arg
            $i++
        }
    }

    # Build volume mount strings
    $volumeWork = "${dockerDir}:/work"
    $volumeClaude = "${claudeConfigDir}:/home/node/.claude"
    $claudeJsonFile = Join-Path $env:USERPROFILE ".claude.json"
    $volumeClaudeJson = "${claudeJsonFile}:/home/node/.claude.json"

    Write-ClaudeDebug "Volume work: $volumeWork"
    Write-ClaudeDebug "Volume claude: $volumeClaude"
    Write-ClaudeDebug "Volume claude.json: $volumeClaudeJson"

    # Invoke docker directly - build args list
    $dockerRunArgs = @(
        "run", "--rm", "-it",
        "--name", $containerName,
        "-v", $volumeWork,
        "-v", $volumeClaude,
        "-w", "/work"
    )

    # Mount .claude.json if it exists
    if (Test-Path $claudeJsonFile) {
        $dockerRunArgs += @("-v", $volumeClaudeJson)
    }

    if ($env:ANTHROPIC_API_KEY) {
        $dockerRunArgs += @("-e", "ANTHROPIC_API_KEY=$env:ANTHROPIC_API_KEY")
    }

    $dockerRunArgs += $extraMounts
    $dockerRunArgs += $script:ClaudeHereImage
    $dockerRunArgs += $remainingArgs

    Write-ClaudeDebug "Args: $($dockerRunArgs -join '|')"

    # Invoke docker
    & docker $dockerRunArgs
    $exitCode = $LASTEXITCODE
    Write-ClaudeDebug "Container exited with code: $exitCode"

    # Sync changes back if we used a filtered copy
    if ($useFiltered -and $tempDir) {
        Write-Host "[SYNC] Syncing changes back to original directory..."
        Sync-FilteredCopy -Source $tempDir -Destination $currentDir
        Remove-Item -Path $tempDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "[SYNC] Done."
    }

    $global:LASTEXITCODE = $exitCode
    return $exitCode
}

# YOLO Mode: Auto-approves all tool usage
function claude_yolo {
    $Arguments = @($args)

    Write-ClaudeDebug "=== claude_yolo called with args: $Arguments"

    # Add --dangerously-skip-permissions flag for YOLO mode
    $yoloArgs = @("--dangerously-skip-permissions") + $Arguments

    claude_here @yoloArgs
}
