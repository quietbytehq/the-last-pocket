#!/usr/bin/env pwsh
# Packs the Windows export as an unsigned Microsoft Store MSIX.
# Needs the Windows SDK (makepri.exe, makeappx.exe); present on GitHub's windows-latest.
# Microsoft signs the package during Store certification, so nothing is signed here.
param(
  [string]$SourceDir = "build/TheLastPocket-Windows",
  [string]$OutDir = "build/msix",
  # Only for local update tests. The Store build always uses <game version>.0.
  [string]$PackageVersion = ""
)
$ErrorActionPreference = "Stop"
Set-Location (Split-Path -Parent $PSScriptRoot)

$project = Get-Content project.godot -Raw
if ($project -notmatch 'config/version="(\d+)\.(\d+)\.(\d+)"') { throw "project.godot has no three-part config/version" }
$gameVersion = "$($Matches[1]).$($Matches[2]).$($Matches[3])"
if (!$PackageVersion) { $PackageVersion = "$gameVersion.0" }
if ($PackageVersion -notmatch '^\d+\.\d+\.\d+\.0$') { throw "Package version must have four parts and end in .0 (got $PackageVersion)" }

if (!(Test-Path (Join-Path $SourceDir "TheLastPocket.exe"))) { throw "Windows export not found in $SourceDir. Run tools/build-windows.sh first." }
$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\10.*\x64\makeappx.exe" -ErrorAction SilentlyContinue |
  Sort-Object { [version]$_.Directory.Parent.Name } -Descending | Select-Object -First 1
if (!$sdk) { throw "Windows SDK makeappx.exe not found" }
$bin = $sdk.DirectoryName
Write-Output "Windows SDK tools: $bin"

New-Item -ItemType Directory -Force $OutDir | Out-Null
$layout = Join-Path $OutDir "layout"
if (Test-Path $layout) { Remove-Item $layout -Recurse -Force }
New-Item -ItemType Directory -Force $layout | Out-Null
Copy-Item (Join-Path $SourceDir "*") $layout -Recurse
Copy-Item "packaging/msix/Assets" (Join-Path $layout "Assets") -Recurse

$manifest = Get-Content "packaging/msix/AppxManifest.xml" -Raw
if (($manifest -split 'Version="0\.0\.0\.0"').Count -ne 2) { throw "Manifest template must contain exactly one version placeholder" }
$manifestPath = Join-Path $layout "AppxManifest.xml"
[IO.File]::WriteAllText((Join-Path (Resolve-Path $layout) "AppxManifest.xml"), $manifest.Replace('Version="0.0.0.0"', "Version=`"$PackageVersion`""), [Text.UTF8Encoding]::new($false))

# Resource index so Windows can pick the scale-200 and target-size icons.
$priConfig = Join-Path (Resolve-Path $OutDir) "priconfig.xml"
& "$bin\makepri.exe" createconfig /cf $priConfig /dq en-US /pv 10.0.0 /o
if ($LASTEXITCODE -ne 0) { throw "makepri createconfig failed ($LASTEXITCODE)" }
[xml]$config = Get-Content $priConfig
# One self-contained package: keep every scale in the main resources.pri.
foreach ($node in @($config.resources.SelectNodes("packaging"))) { [void]$config.resources.RemoveChild($node) }
$config.Save($priConfig)
& "$bin\makepri.exe" new /pr (Resolve-Path $layout) /cf $priConfig /mn $manifestPath /of (Join-Path $layout "resources.pri") /o
if ($LASTEXITCODE -ne 0) { throw "makepri new failed ($LASTEXITCODE)" }

$package = Join-Path (Resolve-Path $OutDir) "TheLastPocket-$PackageVersion-x64.msix"
& "$bin\makeappx.exe" pack /d (Resolve-Path $layout) /p $package /o
if ($LASTEXITCODE -ne 0) { throw "makeappx pack failed ($LASTEXITCODE)" }

# Read the manifest back out of the packed file and compare it with the template.
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($package)
try {
  $reader = [IO.StreamReader]::new($archive.GetEntry("AppxManifest.xml").Open())
  try { [xml]$packed = $reader.ReadToEnd() } finally { $reader.Dispose() }
} finally { $archive.Dispose() }
[xml]$template = $manifest
$packedCapabilities = @($packed.Package.Capabilities.ChildNodes | Where-Object { $_.NodeType -eq "Element" } | ForEach-Object { $_.GetAttribute("Name") }) -join ", "
Write-Output "Packed Identity Name: $($packed.Package.Identity.Name)"
Write-Output "Packed Identity Publisher: $($packed.Package.Identity.Publisher)"
Write-Output "Packed Identity Version: $($packed.Package.Identity.Version)"
Write-Output "Packed DisplayName: $($packed.Package.Properties.DisplayName)"
Write-Output "Packed PublisherDisplayName: $($packed.Package.Properties.PublisherDisplayName)"
Write-Output "Packed Capabilities: $packedCapabilities"
if ($packed.Package.Identity.Name -cne $template.Package.Identity.Name -or
    $packed.Package.Identity.Publisher -cne $template.Package.Identity.Publisher -or
    $packed.Package.Identity.Version -cne $PackageVersion -or
    $packed.Package.Properties.DisplayName -cne $template.Package.Properties.DisplayName -or
    $packed.Package.Properties.PublisherDisplayName -cne $template.Package.Properties.PublisherDisplayName) {
  throw "The packed manifest does not match packaging/msix/AppxManifest.xml"
}

$item = Get-Item $package
$hash = (Get-FileHash $package -Algorithm SHA256).Hash.ToLower()
Write-Output "Package: $($item.Name)"
Write-Output "Version: $PackageVersion (game $gameVersion)"
Write-Output "Size: $($item.Length) bytes"
Write-Output "SHA256: $hash"
if ($env:GITHUB_OUTPUT) {
  "package=$package" >> $env:GITHUB_OUTPUT
  "name=$($item.Name)" >> $env:GITHUB_OUTPUT
  "size=$($item.Length)" >> $env:GITHUB_OUTPUT
  "sha256=$hash" >> $env:GITHUB_OUTPUT
}
