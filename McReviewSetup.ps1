<#
.SYNOPSIS
  McKay's Mini PC review setup. Installs the test software with winget,
  downloads the Computer Test Files from Google Drive, and sets the PC
  up for filming benchmarks.

.INSTRUCTIONS
  Open PowerShell as Administrator and paste this one line:

  irm https://raw.githubusercontent.com/mckayc/McWindows/master/McReviewSetup.ps1 | iex

  Options (download first, then run with switches):
    .\McReviewSetup.ps1 -SkipTestFiles   Only install software
    .\McReviewSetup.ps1 -SkipAmuse       Skip Amuse AI (installed by default, not in winget)
    .\McReviewSetup.ps1 -TestFilesPath "D:\Computer Test Files"

.NOTES
  Safe to re-run. Already-installed programs are skipped by winget.
  A reboot may be needed after Steam, Epic, or driver-related installs.
#>
param(
    [switch]$SkipTestFiles,
    [switch]$SkipAmuse,
    [string]$TestFilesPath = "$env:USERPROFILE\Desktop\Computer Test Files"
)

$ErrorActionPreference = "Continue"
$DriveFolderId = "1OgkA_MCgOXbieK-RGZZuMAAwN7YLb3_B"

# --- Admin check -------------------------------------------------------------
$identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "Please run PowerShell as Administrator, then paste the one-liner again." -ForegroundColor Yellow
    return
}

# --- Winget check ------------------------------------------------------------
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Write-Host "winget not found. Install 'App Installer' from the Microsoft Store, then re-run." -ForegroundColor Yellow
    return
}
# The msstore source often fails on fresh units (certificate error 0x8a15005e)
# and blocks installs. Remove it and pin every install to --source winget.
winget source remove msstore 2>$null | Out-Null

# --- Software ----------------------------------------------------------------
# Test-file programs match the Computer Test Files folder:
# Cura, LibreOffice (spreadsheets), Inkscape, GIMP, darktable, Blender, Krita.
$packages = @(
    @{ Id = "Google.Chrome";                    Name = "Google Chrome" },
    @{ Id = "Ultimaker.Cura";                   Name = "UltiMaker Cura" },
    @{ Id = "TheDocumentFoundation.LibreOffice";Name = "LibreOffice" },
    @{ Id = "Inkscape.Inkscape";                Name = "Inkscape" },
    @{ Id = "GIMP.GIMP";                        Name = "GIMP" },
    @{ Id = "darktable.darktable";              Name = "darktable" },
    @{ Id = "BlenderFoundation.Blender";        Name = "Blender" },
    @{ Id = "KDE.Krita";                        Name = "Krita" },
    # Benchmarks
    @{ Id = "Unigine.HeavenBenchmark";          Name = "Heaven Benchmark" },
    @{ Id = "Unigine.SuperpositionBenchmark";   Name = "Superposition Benchmark" },
    @{ Id = "PrimateLabs.Geekbench.6";          Name = "Geekbench 6" },
    @{ Id = "PrimateLabs.Geekbench.7";          Name = "Geekbench 7" },
    # Local AI chat (Amuse is image/video only, no chat)
    @{ Id = "UnslothAI.Unsloth";                Name = "Unsloth" },
    # Games
    @{ Id = "Valve.Steam";                      Name = "Steam" },
    @{ Id = "EpicGames.EpicGamesLauncher";      Name = "Epic Games Launcher" },
    # Utilities used during filming
    @{ Id = "7zip.7zip";                        Name = "7-Zip" },
    @{ Id = "REALiX.HWiNFO";                    Name = "HWiNFO" }
)

$results = @()
foreach ($pkg in $packages) {
    Write-Host "`nInstalling $($pkg.Name) ($($pkg.Id))..." -ForegroundColor Cyan
    winget install --id $pkg.Id -e --source winget --silent --accept-package-agreements --accept-source-agreements
    # winget exit code -1978335189 means already installed / no upgrade available
    $ok = ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq -1978335189)
    $results += [pscustomobject]@{ Program = $pkg.Name; Status = if ($ok) { "OK" } else { "Check (exit $LASTEXITCODE)" } }
}

# --- Amuse AI (optional, not in winget) --------------------------------------
$amuseInstalled = Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*","HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*" -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -match "Amuse" }
if (-not $amuseInstalled) {
    # Amuse may not register an uninstall entry. Check common install spots,
    # Start Menu shortcuts, a running process, and our own marker file.
    $amusePaths = @(
        "$env:ProgramFiles\Amuse*", "${env:ProgramFiles(x86)}\Amuse*",
        "$env:LOCALAPPDATA\Programs\Amuse*", "$env:LOCALAPPDATA\Amuse*",
        "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\*Amuse*",
        "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\*Amuse*",
        "$env:USERPROFILE\Desktop\Review Results\.amuse-installed"
    )
    foreach ($path in $amusePaths) {
        if (Get-Item $path -ErrorAction SilentlyContinue) { $amuseInstalled = $true; break }
    }
    if (-not $amuseInstalled -and (Get-Process -Name "*Amuse*" -ErrorAction SilentlyContinue)) { $amuseInstalled = $true }
}
if (-not $SkipAmuse -and $amuseInstalled) {
    Write-Host "`nAmuse AI already installed, skipping." -ForegroundColor Cyan
    $results += [pscustomobject]@{ Program = "Amuse AI"; Status = "OK (already installed)" }
}
elseif (-not $SkipAmuse) {
    Write-Host "`nInstalling Amuse AI from GitHub releases..." -ForegroundColor Cyan
    try {
        $release = Invoke-RestMethod "https://api.github.com/repos/saddam213/AmuseAI/releases/latest"
        $asset = $release.assets | Where-Object { $_.name -match '\.exe$' } | Select-Object -First 1
        $installer = Join-Path $env:TEMP $asset.name
        Write-Host "Downloading Amuse ($([math]::Round($asset.size/1MB)) MB), this can take a few minutes..." -ForegroundColor Cyan
        curl.exe -L --progress-bar $asset.browser_download_url -o $installer
        Write-Host "Amuse installer downloaded. If a setup window appears, click through it. This step waits for it to finish." -ForegroundColor Yellow
        Start-Process $installer -Wait
        New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\Desktop\Review Results" | Out-Null
        New-Item -ItemType File -Force -Path "$env:USERPROFILE\Desktop\Review Results\.amuse-installed" | Out-Null
        $results += [pscustomobject]@{ Program = "Amuse AI"; Status = "OK" }
    } catch {
        $results += [pscustomobject]@{ Program = "Amuse AI"; Status = "Failed: $($_.Exception.Message)" }
    }
}

# --- Computer Test Files from Google Drive -----------------------------------
if (-not $SkipTestFiles) {
    Write-Host "`nDownloading Computer Test Files to $TestFilesPath ..." -ForegroundColor Cyan
    # gdown handles public Drive folders and exports Google Sheets to .xlsx
    # Only trust the py launcher. The python command on a fresh unit is usually
    # the Microsoft Store stub, which exists but does nothing.
    if (-not (Get-Command py -ErrorAction SilentlyContinue)) {
        winget install --id Python.Python.3.12 -e --source winget --silent --accept-package-agreements --accept-source-agreements
        $env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User")
    }
    $py = "py"
    Write-Host "Using $py for the test file download..." -ForegroundColor Cyan
    & $py -m ensurepip --upgrade
    & $py -m pip install --upgrade gdown
    if ($LASTEXITCODE -ne 0) { Write-Host "pip install gdown failed, see error above." -ForegroundColor Red }
    New-Item -ItemType Directory -Force -Path $TestFilesPath | Out-Null
    & $py -m gdown "https://drive.google.com/drive/folders/$DriveFolderId" -O $TestFilesPath --remaining-ok
    $fileCount = (Get-ChildItem -Path $TestFilesPath -Recurse -File -ErrorAction SilentlyContinue | Measure-Object).Count
    if ($fileCount -eq 0) {
        Write-Host "First download attempt got 0 files, retrying once..." -ForegroundColor Yellow
        & $py -m gdown "https://drive.google.com/drive/folders/$DriveFolderId" -O $TestFilesPath --remaining-ok
    }
    $fileCount = (Get-ChildItem -Path $TestFilesPath -Recurse -File -ErrorAction SilentlyContinue | Measure-Object).Count
    Write-Host "Test files on disk: $fileCount files in $TestFilesPath" -ForegroundColor Cyan
    $results += [pscustomobject]@{ Program = "Computer Test Files"; Status = if ($fileCount -gt 0) { "OK ($fileCount files)" } else { "FAILED, 0 files. Check gdown output above" } }
}

# --- Filming-friendly settings -----------------------------------------------
Write-Host "`nSetting High performance power plan and disabling screen sleep..." -ForegroundColor Cyan
powercfg /setactive SCHEME_MIN | Out-Null          # High performance
powercfg /change monitor-timeout-ac 0 | Out-Null  # Screen never sleeps on AC
powercfg /change standby-timeout-ac 0 | Out-Null  # PC never sleeps on AC
New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\Desktop\Review Results" | Out-Null


# --- Chrome tab test bookmarks ----------------------------------------------
# Managed bookmarks policy: creates a "Tab Test" folder in Chrome.
# Right-click the folder, "Open all", to time how fast the unit opens tabs.
Write-Host "`nAdding Chrome Tab Test bookmarks folder..." -ForegroundColor Cyan
$tabTest = @(
    @{ name = "YouTube";        url = "https://www.youtube.com" },
    @{ name = "Twitch";         url = "https://www.twitch.tv" },
    @{ name = "Netflix";        url = "https://www.netflix.com" },
    @{ name = "Google Maps";    url = "https://maps.google.com" },
    @{ name = "Amazon";         url = "https://www.amazon.com" },
    @{ name = "Reddit";         url = "https://www.reddit.com" },
    @{ name = "Wikipedia";      url = "https://en.wikipedia.org/wiki/Main_Page" },
    @{ name = "GitHub";         url = "https://github.com" },
    @{ name = "Speedtest";      url = "https://www.speedtest.net" },
    @{ name = "WebGL Aquarium"; url = "https://webglsamples.org/aquarium/aquarium.html" },
    @{ name = "Google Earth";   url = "https://earth.google.com/web/" },
    @{ name = "Canva";          url = "https://www.canva.com" }
)
$managed = @(@{ toplevel_name = "Tab Test" }) + $tabTest
$policyPath = "HKLM:\SOFTWARE\Policies\Google\Chrome"
New-Item -Path $policyPath -Force | Out-Null
New-ItemProperty -Path $policyPath -Name "ManagedBookmarks" -Value ($managed | ConvertTo-Json -Compress) -PropertyType String -Force | Out-Null
$results += [pscustomobject]@{ Program = "Chrome Tab Test bookmarks"; Status = "OK (restart Chrome to see folder)" }

# --- Summary -----------------------------------------------------------------
Write-Host "`n=== Done ===" -ForegroundColor Green
$results | Format-Table -AutoSize
Write-Host "Test files: $TestFilesPath"
Write-Host "Results folder: $env:USERPROFILE\Desktop\Review Results"
Write-Host "Reboot once before benchmarking so Steam, Epic, and drivers settle."
