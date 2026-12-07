# Crisp Jailbreak for Windows: turns a CS:S server set up with srcds-arm (windows\setup.ps1) into
# a jailbreak server: SM_Hosties, jailbreak.cfg, the map cycle, our plugins, and the Discord
# reports and website stats windows that start with the server.
# Safe to re-run: it updates the plugins and keeps your settings, reports and stats.
#
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Server C:\path\to\srcds-arm\server
#
param(
    # The server folder srcds-arm created (it holds srcds-arm.json and start-server.cmd).
    [string]$Server = '',
    # GitHub repository (owner/name, served by GitHub Pages) that gets the website's stats.json.
    # Needs a token in <server>\github-token.txt. 'off' stops publishing. Re-runs keep the last value.
    [string]$StatsRepo = ''
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'   # makes Invoke-WebRequest much faster on PowerShell 5.1
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# PowerShell 5.1 can leave $PSScriptRoot empty inside param() defaults, so resolve it here.
$Repo = $PSScriptRoot
$Downloads = Join-Path $Repo 'downloads'
$HostiesUrl = 'https://github.com/dataviruset/sm-hosties/releases/download/v2.2.0/sm-hosties-2.2.0.zip'

function Write-Step($msg) { Write-Host "==> $msg" -ForegroundColor Cyan }
function Write-Warn($msg) { Write-Host "WARN: $msg" -ForegroundColor Yellow }

function Get-File([string]$Url) {
    New-Item -ItemType Directory -Force $Downloads | Out-Null
    $dest = Join-Path $Downloads ([IO.Path]::GetFileName($Url))
    if (-not (Test-Path $dest)) {
        Write-Step "downloading $([IO.Path]::GetFileName($Url))"
        Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile "$dest.part"
        Move-Item -Force "$dest.part" $dest
    }
    $hash = (Get-FileHash -Algorithm SHA256 $dest).Hash.ToLower()
    Write-Host "    $([IO.Path]::GetFileName($dest)) sha256=$hash ($([math]::Round((Get-Item $dest).Length / 1KB)) KB)"
    return $dest
}

# Copies $From into $To. Files under the given config folders are only copied if missing.
function Copy-Tree([string]$From, [string]$To, [string[]]$KeepExisting = @()) {
    Get-ChildItem -Path $From -Recurse -File | ForEach-Object {
        $rel = $_.FullName.Substring($From.Length).TrimStart('\')
        $dst = Join-Path $To $rel
        $keep = $false
        foreach ($k in $KeepExisting) { if ($rel -like "$k\*") { $keep = $true } }
        if ($keep -and (Test-Path $dst)) { return }
        New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
        Copy-Item -Force $_.FullName $dst
    }
}

# ---- 0. the srcds-arm server -----------------------------------------------------
if (-not $Server) { throw "Give the server folder srcds-arm made: install.ps1 -Server C:\path\to\srcds-arm\server" }
$Server = (Resolve-Path $Server).Path
$baseJson = Join-Path $Server 'srcds-arm.json'
if (-not (Test-Path $baseJson)) {
    throw "$Server is not a srcds-arm server folder (no srcds-arm.json). Set up the server with srcds-arm's windows\setup.ps1 first."
}
$base = Get-Content $baseJson -Raw | ConvertFrom-Json
$GameDir = $base.gamedir
$Cstrike = Join-Path $GameDir 'cstrike'
$t0 = Get-Date

# Windows cannot replace files the running server has open.
$running = Get-Process srcds, srcds_win64 -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and $_.Path.StartsWith((Resolve-Path $GameDir).Path, [StringComparison]::OrdinalIgnoreCase) }
if ($running) {
    throw "The server is running. Stop it first (Stop in the admin panel, or close the server window), then run this again."
}
$scripting = Join-Path $Cstrike 'addons\sourcemod\scripting'
$spcomp = Join-Path $scripting 'spcomp.exe'
if (-not (Test-Path $spcomp)) {
    throw "SourceMod is not installed on this server. Run srcds-arm's windows\setup.ps1 without -NoSourceMod first."
}

# ---- 1. SM_Hosties + jailbreak.cfg ---------------------------------------------------
$zip = Get-File $HostiesUrl
$tmp = Join-Path $env:TEMP ("crisp-jailbreak-" + [guid]::NewGuid().ToString('N'))
Expand-Archive -Path $zip -DestinationPath $tmp -Force
$root = (Get-ChildItem $tmp -Recurse -Directory -Filter addons | Select-Object -First 1).Parent.FullName
Copy-Tree $root $Cstrike -KeepExisting @('cfg')
Remove-Item -Recurse -Force $tmp
Copy-Item -Force (Join-Path $Repo 'cfg\jailbreak.cfg') (Join-Path $Cstrike 'cfg\jailbreak.cfg')
$serverCfg = Join-Path $Cstrike 'cfg\server.cfg'
if (-not (Test-Path $serverCfg) -or -not (Select-String -Quiet -Path $serverCfg -Pattern '^exec jailbreak.cfg')) {
    Add-Content -Encoding ascii $serverCfg @('', '// added by Crisp Jailbreak', 'exec jailbreak.cfg')
}
Write-Step "installed SM_Hosties 2.2.0 and jailbreak.cfg"

# ---- 2. our plugins --------------------------------------------------------------------
$built = @()
foreach ($sp in Get-ChildItem (Join-Path $Repo 'plugins') -Filter *.sp) {
    $smx = Join-Path $Cstrike "addons\sourcemod\plugins\$($sp.BaseName).smx"
    $out = & $spcomp $sp.FullName "-i$(Join-Path $scripting 'include')" "-o$smx" 2>&1
    if ($LASTEXITCODE -ne 0) { $out | Write-Host; throw "plugin $($sp.Name) did not compile" }
    $built += $sp.BaseName
}
Write-Step "compiled plugins: $($built -join ', ')"

# ---- 3. map cycle -------------------------------------------------------------------------
# Our list plus jailbreak maps (jb_/ba_) already in the server's cycle (added with srcds-arm's
# import-maps.ps1), keeping only maps that are actually on the server: a missing map stops the
# rotation. Stock maps like de_dust2 are left out.
$present = @(); $missing = @()
$serverCycle = Join-Path $Cstrike 'cfg\mapcycle.txt'
$wanted = @(Get-Content (Join-Path $Repo 'mapcycle.txt'))
if (Test-Path $serverCycle) { $wanted += @(Get-Content $serverCycle | Where-Object { $_.Trim() -match '^(jb|ba)_' }) }
foreach ($line in $wanted) {
    $m = ($line -split '//')[0].Trim()
    if (-not $m -or $present -contains $m) { continue }
    if (Test-Path (Join-Path $Cstrike "maps\$m.bsp")) { $present += $m } elseif ($missing -notcontains $m) { $missing += $m }
}
if ($present.Count) {
    Set-Content -Encoding ascii $serverCycle $present
    Write-Step "map cycle: $($present -join ', ')"
} else {
    Write-Warn "no jailbreak maps on the server yet; add some with srcds-arm's windows\import-maps.ps1, then run this again"
}
if ($missing.Count) { Write-Warn "not on the server yet: $($missing -join ', ')" }

# ---- 4. settings kept between runs -------------------------------------------------------------
$ourJson = Join-Path $Server 'crisp-jailbreak.json'
if (-not $StatsRepo -and (Test-Path $ourJson)) {
    $old = Get-Content $ourJson -Raw | ConvertFrom-Json
    if ($old.PSObject.Properties.Name -contains 'stats_repo') { $StatsRepo = $old.stats_repo }
}
# Servers set up before the jailbreak setup had its own repo kept it in srcds-arm.json.
if (-not $StatsRepo -and $base.PSObject.Properties.Name -contains 'stats_repo') { $StatsRepo = $base.stats_repo }
if (-not $StatsRepo) { $StatsRepo = 'off' }
if ($StatsRepo -ne 'off' -and $StatsRepo -notmatch '^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$') {
    throw "-StatsRepo must look like owner/name (for example crisptech/jailbreak-data), or 'off'."
}
[ordered]@{ repo = $Repo; stats_repo = $StatsRepo } | ConvertTo-Json | Set-Content -Encoding utf8 $ourJson

# ---- 5. windows that start with the server ------------------------------------------------------
# srcds-arm's start-server.cmd runs every server\start-extras\*.cmd before it starts the game.
$extrasDir = Join-Path $Server 'start-extras'
New-Item -ItemType Directory -Force $extrasDir | Out-Null
$lan = $base.lan_ip; $port = $base.port
$publish = ''
if ($StatsRepo -ne 'off') { $publish = ' --github-repo ' + $StatsRepo + ' --github-token-file "%~dp0..\github-token.txt"' }
Set-Content -Encoding ascii (Join-Path $extrasDir 'crisp-jailbreak.cmd') @(
    'rem Written by Crisp Jailbreak install.ps1. Do not edit: run it again.',
    'rem Posts !report reports to Discord once server\discord-webhook.txt exists. A second copy exits (lock file).',
    ('where python >nul 2>nul && start "CS:S Discord reports" /min python "' + $Repo + '\tools\report_relay.py" --reports "%~dp0..\css\cstrike\addons\sourcemod\data\jb_reports\reports.jsonl" --webhook-file "%~dp0..\discord-webhook.txt"'),
    'rem Writes server\stats\stats.json for the website every 5 minutes and, with -StatsRepo, puts it on GitHub.',
    ('where python >nul 2>nul && start "CS:S website stats" /min python "' + $Repo + '\tools\stats_export.py" --db "%~dp0..\css\cstrike\addons\sourcemod\data\sqlite\jb_stats.sq3" --out "%~dp0..\stats\stats.json" --server ' + $lan + ':' + $port + $publish)
)
Write-Step "start-extras\crisp-jailbreak.cmd: Discord reports and website stats windows"

# ---- 6. start on a jailbreak map ---------------------------------------------------------------
if ($present.Count -and $present -notcontains $base.map) {
    $setup = Join-Path $base.repo 'windows\setup.ps1'
    Write-Step "start map: $($present[0]) (running srcds-arm setup to update the start script)"
    & $setup -Dir $Server -Port $base.port -Slots $base.slots -Arch $base.arch -Map $present[0] -SkipGameUpdate
}

$mins = [math]::Round(((Get-Date) - $t0).TotalMinutes, 1)
Write-Host ""
Write-Host "Crisp Jailbreak installed in $mins min." -ForegroundColor Green
Write-Host "  start the server with: $(Join-Path $Server 'start-server.cmd')"
Write-Host "  Discord reports: save your webhook link in $(Join-Path $Server 'discord-webhook.txt')"
Write-Host "  website stats:   $(Join-Path $Server 'stats\stats.json') (every 5 minutes)"
if ($StatsRepo -ne 'off') {
    Write-Host "                   published to GitHub repo $StatsRepo once $(Join-Path $Server 'github-token.txt') exists"
}
