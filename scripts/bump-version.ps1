#requires -Version 5.1
<#
.SYNOPSIS
Updates the VODKA REVIVED version across all runtime and launcher manifests in lockstep.
.DESCRIPTION
Updates apps/larp/Cargo.toml, Cargo.lock (larp), launcher/src-tauri/Cargo.toml,
launcher/src-tauri/Cargo.lock (larp-launcher), launcher/src-tauri/tauri.conf.json,
and launcher/package.json so scripts/build-release.ps1 version checks stay aligned.
.PARAMETER Version
Target SemVer string (X.Y.Z, X.Y.Z-beta.N, or X.Y.Z-rc.N, without a leading 'v').
.EXAMPLE
.\scripts\bump-version.ps1 -Version 0.9.3
.EXAMPLE
.\scripts\bump-version.ps1 -Version 0.9.3-beta.1
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$Version
)

$ErrorActionPreference = 'Stop'
$Version = $Version.Trim()
if ($Version -cnotmatch '^\d+\.\d+\.\d+(?:-(?:beta|rc)\.\d+)?$') {
    throw "Invalid version '$Version'. Expected X.Y.Z, X.Y.Z-beta.N, or X.Y.Z-rc.N (no leading 'v')."
}

$repo = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
$utf8NoBom = [Text.UTF8Encoding]::new($false)

function Update-TomlPackageVersion([string]$RelativePath, [string]$PackageName, [string]$NewVersion) {
    $fullPath = Join-Path $repo $RelativePath
    $raw = [IO.File]::ReadAllText($fullPath)
    $escaped = [regex]::Escape($PackageName)
    $pattern = '(?ms)(^(?:\[package\]|\[\[package\]\])\r?\n(?:(?!\[)[^\r\n]*\r?\n)*?name\s*=\s*"' + $escaped + '"\r?\n(?:(?!\[)[^\r\n]*\r?\n)*?^version\s*=\s*")([^"]+)(")'
    $matchesFound = [regex]::Matches($raw, $pattern)
    if ($matchesFound.Count -ne 1) {
        throw "Expected exactly one '$PackageName' package entry in $RelativePath (found $($matchesFound.Count))."
    }
    $updated = [regex]::Replace($raw, $pattern, ('${1}' + $NewVersion + '${3}'), 1)
    [IO.File]::WriteAllText($fullPath, $updated, $utf8NoBom)
}

function Update-JsonVersion([string]$RelativePath, [string]$NewVersion) {
    $fullPath = Join-Path $repo $RelativePath
    $raw = [IO.File]::ReadAllText($fullPath)
    $pattern = '(?m)(^\s*"version"\s*:\s*")([^"]+)(")'
    if ([regex]::Matches($raw, $pattern).Count -lt 1) {
        throw "Could not find top-level version field in $RelativePath."
    }
    $updated = [regex]::Replace($raw, $pattern, ('${1}' + $NewVersion + '${3}'), 1)
    [IO.File]::WriteAllText($fullPath, $updated, $utf8NoBom)
}

Update-TomlPackageVersion 'apps\larp\Cargo.toml' 'larp' $Version
Update-TomlPackageVersion 'Cargo.lock' 'larp' $Version
Update-TomlPackageVersion 'launcher\src-tauri\Cargo.toml' 'larp-launcher' $Version
Update-TomlPackageVersion 'launcher\src-tauri\Cargo.lock' 'larp-launcher' $Version
Update-JsonVersion 'launcher\src-tauri\tauri.conf.json' $Version
Update-JsonVersion 'launcher\package.json' $Version

$baseVersion = ($Version -split '-', 2)[0]
$changelog = [IO.File]::ReadAllText((Join-Path $repo 'CHANGELOG.md'))
$topHeading = ([regex]::Match($changelog, '(?m)^## (\d\S*)')).Groups[1].Value
if ($topHeading -cne $Version -and $topHeading -cne $baseVersion) {
    Write-Warning "CHANGELOG.md top section is '$topHeading'. Add '## $baseVersion - ...' to CHANGELOG.md before running scripts\build-release.ps1."
}

Write-Host "Updated all manifests to version $Version."
