# PowerShell Install Script for claude_here
# Downloads the script and sets up shell integration

# Set console output encoding to UTF-8
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$ReleaseUrl = "https://github.com/calumjs/claude_here/releases/download/latest"

# Download the main script
$scriptPath = "$env:USERPROFILE\.claude_here.ps1"
Write-Host "[DOWNLOAD] Downloading claude_here.ps1..." -ForegroundColor Cyan
try {
    Invoke-WebRequest -Uri "$ReleaseUrl/claude_here.ps1" -OutFile $scriptPath -UseBasicParsing
    Write-Host "[OK] Downloaded to: $scriptPath" -ForegroundColor Green
} catch {
    Write-Host "[ERROR] Failed to download claude_here.ps1: $_" -ForegroundColor Red
    exit 1
}

# Source the script to load functions
Write-Host "[RELOAD] Loading claude_here functions..." -ForegroundColor Cyan
try {
    . $scriptPath
} catch {
    Write-Host "[ERROR] Failed to load claude_here functions: $_" -ForegroundColor Red
    exit 1
}

# Set up Docker files
Write-Host ""
Write-Host "[SETUP] Setting up Docker files..." -ForegroundColor Cyan
$dockerDir = "$env:USERPROFILE\.claude_here\docker"
if (-not (Test-Path $dockerDir)) {
    New-Item -ItemType Directory -Path $dockerDir -Force | Out-Null
}

# Download Dockerfile
try {
    Invoke-WebRequest -Uri "$ReleaseUrl/Dockerfile" -OutFile "$dockerDir\Dockerfile" -UseBasicParsing
    Write-Host "[OK] Downloaded Dockerfile" -ForegroundColor Green
} catch {
    Write-Host "[WARNING] Could not download Dockerfile - you may need to build manually" -ForegroundColor Yellow
}

# Update PowerShell profiles
Write-Host ""
Write-Host "[PROFILE] Updating PowerShell profiles..." -ForegroundColor Cyan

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

    # Check if already installed
    if ($profileContent.Contains($markerStart)) {
        Write-Host "   [OK] $(Split-Path $ProfilePath -Leaf) (already configured)" -ForegroundColor Gray
        return
    }

    # Add marker block
    $scriptPathEscaped = $scriptPath.Replace("'", "''")
    $block = "`n`n$markerStart`nif (Test-Path '$scriptPathEscaped') {`n    . '$scriptPathEscaped'`n}`n$markerEnd`n"

    $profileContent = $profileContent + $block
    Set-Content -Path $ProfilePath -Value $profileContent
    Write-Host "   [OK] $(Split-Path $ProfilePath -Leaf)" -ForegroundColor Gray
}

# Update the actual $PROFILE (may be in OneDrive or other location)
Update-ProfileWithMarkers -ProfilePath $PROFILE

# Also update standard locations as fallback
$pwshProfile = "$env:USERPROFILE\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"
if ($pwshProfile -ne $PROFILE) {
    Update-ProfileWithMarkers -ProfilePath $pwshProfile
}

$winPsProfile = "$env:USERPROFILE\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1"
if ($winPsProfile -ne $PROFILE) {
    Update-ProfileWithMarkers -ProfilePath $winPsProfile
}

# Create global command wrappers for cmd.exe and other shells
Write-Host ""
Write-Host "[SETUP] Creating global commands..." -ForegroundColor Cyan
$windowsAppsDir = "$env:LOCALAPPDATA\Microsoft\WindowsApps"

$claudeHereCmd = @"
@echo off
powershell -NoLogo -ExecutionPolicy Bypass -Command ". '%USERPROFILE%\.claude_here.ps1'; claude_here %*"
"@

$claudeYoloCmd = @"
@echo off
powershell -NoLogo -ExecutionPolicy Bypass -Command ". '%USERPROFILE%\.claude_here.ps1'; claude_yolo %*"
"@

try {
    Set-Content -Path "$windowsAppsDir\claude_here.cmd" -Value $claudeHereCmd -Force
    Set-Content -Path "$windowsAppsDir\claude_yolo.cmd" -Value $claudeYoloCmd -Force
    Write-Host "[OK] Created claude_here.cmd and claude_yolo.cmd" -ForegroundColor Green
} catch {
    Write-Host "[WARNING] Could not create global commands: $_" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "[OK] Installation complete!" -ForegroundColor Green
Write-Host ""
Write-Host "You can now use 'claude_here' from any terminal (PowerShell or CMD)." -ForegroundColor Cyan
Write-Host ""
Write-Host "Try: claude_here --help" -ForegroundColor Yellow
Write-Host ""
Write-Host "[INFO] On first run, a browser will open to authenticate with your Claude Max subscription." -ForegroundColor Cyan
