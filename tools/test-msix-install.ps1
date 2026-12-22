#!/usr/bin/env pwsh
# CI-only install test for the Microsoft Store package. It never signs the
# release artifact: it signs throwaway COPIES with a self-signed certificate
# created on the runner, sideloads them, runs two installed instances over
# loopback LAN, and checks where the game's data lands and that it survives an
# update. Needs an elevated Windows session (GitHub's windows-latest is).
param(
  [Parameter(Mandatory)][string]$Package,
  [string]$UpdateOutDir = "build/msix-update"
)
$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)
$identity = "QuietByteHQ.TheLastPocket"
$publisher = "CN=68A22DCF-856A-47F9-BCC7-AE6402326712"
$dataTail = "godot\app_userdata\QuietByte Billiards"
$tempRoot = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { $env:TEMP }
$work = Join-Path $tempRoot "msix-install-test"
if (Test-Path $work) { Remove-Item $work -Recurse -Force }
New-Item -ItemType Directory -Force $work | Out-Null
$notes = [System.Collections.Generic.List[string]]::new()
function Note([string]$line) { Write-Output $line; $notes.Add($line) }

$signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\signtool.exe" |
  Sort-Object { [version]$_.Directory.Parent.Name } -Descending | Select-Object -First 1
if (!$signtool) { throw "signtool.exe not found" }

$cert = New-SelfSignedCertificate -Type Custom -Subject $publisher -KeyUsage DigitalSignature `
  -FriendlyName "The Last Pocket CI sideload test" -CertStoreLocation "Cert:\CurrentUser\My" `
  -NotAfter (Get-Date).AddDays(2) -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.3", "2.5.29.19={text}")
$cer = Join-Path $work "test.cer"
Export-Certificate -Cert $cert -FilePath $cer | Out-Null
$trusted = Import-Certificate -FilePath $cer -CertStoreLocation "Cert:\LocalMachine\TrustedPeople"

function Install-SignedCopy([string]$source, [string]$label) {
  $copy = Join-Path $work "$label.msix"
  Copy-Item $source $copy
  & $signtool.FullName sign /fd SHA256 /sha1 $cert.Thumbprint $copy | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "signtool failed for $label ($LASTEXITCODE)" }
  Add-AppxPackage -Path $copy
  $installed = Get-AppxPackage -Name $identity
  if (!$installed) { throw "Package not registered after installing $label" }
  return $installed
}

function Get-FreeUdpPort {
  $socket = [System.Net.Sockets.UdpClient]::new(0)
  try { return $socket.Client.LocalEndPoint.Port } finally { $socket.Close() }
}

# Starts an installed host and guest inside the package context (the way a
# Start-menu launch runs them) and waits for both to finish a short LAN match.
# Starting the exe by path would run it outside the package, without the
# package-private AppData folder, so that is deliberately not used here.
function Invoke-LanMatch([string]$family, [string]$exe, [string]$label) {
  $folder = Join-Path $work "lan-$label"
  New-Item -ItemType Directory -Force $folder | Out-Null
  $port = Get-FreeUdpPort
  if ($port -gt 65000) { $port = 28772 }
  foreach ($role in "host", "guest") {
    $log = Join-Path $folder "$role.log"
    Invoke-CommandInDesktopPackage -PackageFamilyName $family -AppId "TheLastPocket" -Command $exe `
      -Args "--headless --log-file `"$log`" -- --lan-smoke-$role=$port --lan-smoke-folder=$folder"
  }
  $deadline = (Get-Date).AddSeconds(75)
  while ((Get-Date) -lt $deadline -and !((Test-Path (Join-Path $folder "host-report")) -and (Test-Path (Join-Path $folder "guest-report")))) { Start-Sleep -Milliseconds 300 }
  $exitDeadline = (Get-Date).AddSeconds(20)
  while ((Get-Date) -lt $exitDeadline -and (Get-Process -Name "TheLastPocket" -ErrorAction SilentlyContinue)) { Start-Sleep -Milliseconds 300 }
  Get-Process -Name "TheLastPocket" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  $total = 0
  foreach ($role in "host", "guest") {
    $log = if (Test-Path (Join-Path $folder "$role.log")) { Get-Content (Join-Path $folder "$role.log") -Raw } else { "" }
    Write-Host "--- installed $role ($label) ---"; Write-Host $log
    if (!(Test-Path (Join-Path $folder "$role-report"))) { throw "Installed $role produced no report ($label)" }
    $report = Get-Content (Join-Path $folder "$role-report") -Raw | ConvertFrom-Json
    if ($report.failures -ne 0 -or $log -match 'SCRIPT ERROR|Parse Error|Compile Error') { throw "Installed $role failed ($label): failures $($report.failures)" }
    $total += $report.checks
  }
  return $total
}

$realBackup = $null
try {
  $before = Get-AppxPackage -Name $identity
  if ($before) { throw "Package already installed on this machine; refusing to touch it" }

  $installed = Install-SignedCopy (Resolve-Path $Package) "first"
  $family = $installed.PackageFamilyName
  $exe = Join-Path $installed.InstallLocation "TheLastPocket.exe"
  Note "Installed $($installed.PackageFullName)"
  Note "Publisher: $($installed.Publisher) | signature kind: $($installed.SignatureKind)"
  if ($installed.Publisher -ne $publisher) { throw "Installed publisher differs from Partner Center value" }
  if (!(Test-Path $exe)) { throw "Game executable missing from the installed package" }
  foreach ($needed in "audio\music.mp3", "Assets\StoreLogo.png", "resources.pri") {
    if (!(Test-Path (Join-Path $installed.InstallLocation $needed))) { throw "Installed package is missing $needed" }
  }

  $virtual = Join-Path $env:LOCALAPPDATA "Packages\$family\LocalCache\Roaming\$dataTail"
  $real = Join-Path $env:APPDATA $dataTail
  $realTop = Join-Path $env:APPDATA "godot"
  $elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  Note "Test session elevated (administrator): $elevated | Windows: $([Environment]::OSVersion.Version)"

  # Where does Windows put a NEW AppData folder written from inside this package?
  $probeName = "QuietByteMsixProbe"
  Invoke-CommandInDesktopPackage -PackageFamilyName $family -AppId "TheLastPocket" -Command "cmd.exe" `
    -Args "/c mkdir `"%APPDATA%\$probeName`" & echo probe> `"%APPDATA%\$probeName\probe.txt`""
  Start-Sleep -Seconds 4
  $probePrivate = Test-Path (Join-Path $env:LOCALAPPDATA "Packages\$family\LocalCache\Roaming\$probeName\probe.txt")
  $probeReal = Test-Path (Join-Path $env:APPDATA "$probeName\probe.txt")
  Note "AppData probe from inside the package: package-private copy $probePrivate | normal roaming copy $probeReal"
  Remove-Item (Join-Path $env:APPDATA $probeName) -Recurse -Force -ErrorAction SilentlyContinue

  # Fresh-PC case: on the CI runner, earlier steps ran the game from source and left an
  # unpackaged data folder. Set it aside (restored afterwards) so the installed game
  # creates its folder from nothing. Never done outside CI: a real player's saves stay put.
  # The whole top-level "godot" folder is set aside, because Windows only redirects
  # AppData folders whose top-level parent does not already exist unpackaged
  # (seen in CI run 51135611049). The Godot editor used by earlier steps creates it.
  if ($env:GITHUB_ACTIONS -eq "true" -and (Test-Path $realTop)) {
    $realBackup = Join-Path $env:APPDATA "godot-ci-backup"
    if (Test-Path $realBackup) { Remove-Item $realBackup -Recurse -Force }
    Rename-Item $realTop $realBackup
  }
  $fresh = !(Test-Path $realTop)
  Note "Unpackaged %APPDATA%\godot folder present before the first packaged launch: $(!$fresh)"

  $filesBefore = @(Get-ChildItem $installed.InstallLocation -Recurse -File | ForEach-Object { "$($_.FullName)|$($_.Length)" })
  $started = Get-Date
  $checks = Invoke-LanMatch $family $exe "first"
  Note "LAN host/join between two installed instances: $checks checks, 0 failures"

  # The game's settings must have been written to its user-data folder, wherever Windows maps it.
  $written = @(@($virtual, $real) | Where-Object { (Test-Path (Join-Path $_ "lan.cfg")) -and (Get-Item (Join-Path $_ "lan.cfg")).LastWriteTime -ge $started })
  if ($written.Count -eq 0) { throw "The installed game did not save its LAN settings anywhere" }
  $dataDir = $written[0]
  $virtualFile = Join-Path $dataDir "lan.cfg"
  $where = if ($dataDir -eq $virtual) { "package-private folder (redirected by MSIX)" } else { "normal roaming folder (not redirected in this session)" }
  Note "Game data location observed: $where"
  Note "Path: $dataDir"
  if ($fresh -and $dataDir -ne $virtual) { throw "With no earlier %APPDATA%\godot folder, the packaged game should use the package-private folder" }
  if ($fresh -and (Test-Path $realTop)) { throw "The packaged game created an unpackaged data folder" }
  $filesAfter = @(Get-ChildItem $installed.InstallLocation -Recurse -File | ForEach-Object { "$($_.FullName)|$($_.Length)" })
  $changed = @(Compare-Object $filesBefore $filesAfter)
  Note "Files added or changed beside the executable during play: $($changed.Count)"
  if ($changed.Count -ne 0) { $changed | Format-Table | Out-String | Write-Output; throw "The installed game changed files in its install folder" }

  # Second launch must read what the first one wrote.
  $checks = Invoke-LanMatch $family $exe "relaunch"
  if (!(Test-Path $virtualFile)) { throw "Settings lost between launches" }
  Note "Second launch: $checks LAN checks passed; settings file still present"
  $marker = Join-Path $dataDir "saves"
  New-Item -ItemType Directory -Force $marker | Out-Null
  $markerFile = Join-Path $marker "ci-update-marker.txt"
  Set-Content $markerFile "kept across update"

  # Update: a higher-versioned package built from the same layout inputs.
  $parts = $installed.Version.Split(".")
  $next = "$($parts[0]).$($parts[1]).$([int]$parts[2] + 1).0"
  & (Join-Path $PSScriptRoot "build-msix.ps1") -OutDir $UpdateOutDir -PackageVersion $next | Out-Null
  $updatePackage = Get-ChildItem $UpdateOutDir -Filter "*.msix" | Select-Object -First 1
  $updated = Install-SignedCopy $updatePackage.FullName "update"
  if ($updated.Version -ne $next) { throw "Update did not install: still $($updated.Version)" }
  Note "Updated in place from $($installed.Version) to $($updated.Version)"
  if (!(Test-Path $virtualFile) -or !(Test-Path $markerFile) -or (Get-Content $markerFile -Raw).Trim() -ne "kept across update") { throw "Game data did not survive the update" }
  Note "After update: lan.cfg present ($(Test-Path $virtualFile)), saves folder marker present ($(Test-Path $markerFile))"
  $checks = Invoke-LanMatch $updated.PackageFamilyName (Join-Path $updated.InstallLocation "TheLastPocket.exe") "updated"
  Note "Updated package: $checks LAN checks passed"
  Note "RESULT: install, LAN host/join, saved data across relaunch and update all passed (headless, loopback, one machine)"
}
finally {
  if ($realBackup -and (Test-Path $realBackup)) {
    if (Test-Path $realTop) { Write-Warning "Left $realBackup in place because $realTop exists" } else { Rename-Item $realBackup $realTop }
  }
  Get-AppxPackage -Name $identity | Remove-AppxPackage -ErrorAction SilentlyContinue
  if ($trusted) { Remove-Item "Cert:\LocalMachine\TrustedPeople\$($trusted.Thumbprint)" -ErrorAction SilentlyContinue }
  Remove-Item "Cert:\CurrentUser\My\$($cert.Thumbprint)" -ErrorAction SilentlyContinue
  if ($env:GITHUB_STEP_SUMMARY) {
    "### MSIX install test" >> $env:GITHUB_STEP_SUMMARY
    foreach ($line in $notes) { "- $line" >> $env:GITHUB_STEP_SUMMARY }
  }
}
