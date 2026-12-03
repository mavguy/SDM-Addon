<#
SDM Uploader: sends the SDM addon's website export to sdmguild.com.

Optional. Members never need it to use the addon. One member (an officer,
say) running it is enough for the whole guild's data to reach the website.

How it works: in game, turn on "Website export" in SDM's Options. Each time
you log out, the addon writes a snapshot into its saved variables
(WTF\Account\<ACCOUNT>\SavedVariables\SDM.lua). This script notices the file
changed, reads the snapshot and posts it to the website.

  .\SDM-Uploader.ps1            watch and upload after every logout
  .\SDM-Uploader.ps1 -Once      upload the current snapshot and stop
  .\SDM-Uploader.ps1 -DryRun    show what would be sent, send nothing

Settings live in uploader.config.json next to this script (see
uploader.config.example.json). Works with Windows PowerShell 5.1.
#>
[CmdletBinding()]
param(
    [switch]$Once,
    [switch]$DryRun,
    [string]$Config = (Join-Path $PSScriptRoot 'uploader.config.json')
)

$ErrorActionPreference = 'Stop'

function Write-Log([string]$Message, [string]$Color = 'Gray') {
    Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $Message) -ForegroundColor $Color
}

function Read-Config {
    if (-not (Test-Path -LiteralPath $Config)) {
        throw "No settings file. Copy uploader.config.example.json to uploader.config.json and fill it in."
    }
    $settings = Get-Content -LiteralPath $Config -Raw | ConvertFrom-Json
    if (-not $settings.url) { throw "uploader.config.json needs a url." }
    if (-not $settings.token -and -not $DryRun) { throw "uploader.config.json needs the upload token an officer gave you." }
    return $settings
}

# The SDM.lua saved-variables files of this PC's WoW: Forever accounts.
function Find-SavedVariables($settings) {
    if ($settings.savedVariables) {
        return @($settings.savedVariables)
    }
    $roots = @()
    if ($settings.wowFolder) { $roots += $settings.wowFolder }
    $roots += @(
        "${env:ProgramFiles(x86)}\World of Warcraft",
        "$env:ProgramFiles\World of Warcraft",
        'C:\World of Warcraft', 'D:\World of Warcraft', 'E:\World of Warcraft',
        'C:\Games\World of Warcraft', 'D:\Games\World of Warcraft'
    )
    $found = @()
    foreach ($root in $roots) {
        $accounts = Join-Path $root '_forever_\WTF\Account'
        if (Test-Path -LiteralPath $accounts) {
            $found += Get-ChildItem -LiteralPath $accounts -Directory | ForEach-Object {
                Join-Path $_.FullName 'SavedVariables\SDM.lua'
            } | Where-Object { Test-Path -LiteralPath $_ }
        }
    }
    return $found
}

# Reads SDMExport out of SDM.lua: { at, guild, by, json }.
function Read-Export([string]$Path) {
    $text = [System.IO.File]::ReadAllText($Path)
    $start = $text.IndexOf('SDMExport = {')
    if ($start -lt 0) { return $null }
    $block = $text.Substring($start)
    $data = [regex]::Match($block, '\["data"\]\s*=\s*"([A-Za-z0-9+/=]+)"')
    if (-not $data.Success) { return $null }
    $at = [regex]::Match($block, '\["at"\]\s*=\s*(\d+)')
    $guild = [regex]::Match($block, '\["guild"\]\s*=\s*"((?:[^"\\]|\\.)*)"')
    $format = [regex]::Match($block, '\["format"\]\s*=\s*(\d+)')
    $bytes = [Convert]::FromBase64String($data.Groups[1].Value)
    return [pscustomobject]@{
        At     = if ($at.Success) { [long]$at.Groups[1].Value } else { 0 }
        Guild  = if ($guild.Success) { $guild.Groups[1].Value } else { '' }
        Format = if ($format.Success) { [int]$format.Groups[1].Value } else { 0 }
        Json   = [System.Text.Encoding]::UTF8.GetString($bytes)
    }
}

function Send-Export($settings, $export, [string]$Path) {
    $when = [DateTimeOffset]::FromUnixTimeSeconds($export.At).LocalDateTime
    if ($DryRun) {
        Write-Log ("Would send {0:N0} bytes from {1} ({2}, exported {3})" -f $export.Json.Length, $Path, $export.Guild, $when) 'Yellow'
        return $true
    }
    $headers = @{
        Authorization   = "Bearer $($settings.token)"
        'X-SDM-Format'  = "$($export.Format)"
        'X-SDM-Exported' = "$($export.At)"
    }
    $body = [System.Text.Encoding]::UTF8.GetBytes($export.Json)
    for ($try = 1; $try -le 3; $try++) {
        try {
            $response = Invoke-WebRequest -Uri $settings.url -Method Post -Headers $headers -Body $body `
                -ContentType 'application/json; charset=utf-8' -UseBasicParsing -TimeoutSec 60
            Write-Log ("Sent the snapshot of {0} (exported {1}): {2}" -f $export.Guild, $when, $response.StatusCode) 'Green'
            return $true
        } catch {
            $status = $_.Exception.Response.StatusCode.value__
            if ($status -in 400, 401, 403, 413) {
                Write-Log "The website refused the upload ($status). Check the token in uploader.config.json." 'Red'
                return $false
            }
            Write-Log "Upload failed (try $try of 3): $($_.Exception.Message)" 'Yellow'
            Start-Sleep -Seconds (10 * $try)
        }
    }
    return $false
}

$settings = Read-Config
$files = @(Find-SavedVariables $settings)
if ($files.Count -eq 0) {
    throw "Couldn't find SDM.lua. Log in once with SDM installed, or set savedVariables in uploader.config.json."
}
foreach ($file in $files) { Write-Log "Watching $file" }

$sent = @{}      # file -> export time already sent
$seen = @{}      # file -> last write time looked at
$interval = if ($settings.pollSeconds) { [int]$settings.pollSeconds } else { 30 }

while ($true) {
    foreach ($file in $files) {
        if (-not (Test-Path -LiteralPath $file)) { continue }
        $written = (Get-Item -LiteralPath $file).LastWriteTimeUtc
        if ($seen[$file] -eq $written -and -not $Once) { continue }
        $seen[$file] = $written
        try {
            $export = Read-Export $file
        } catch {
            Write-Log "Couldn't read $file yet: $($_.Exception.Message)" 'Yellow'
            continue
        }
        if (-not $export) {
            if ($Once) { Write-Log "No export in $file. Turn on 'Website export' in SDM's Options, then log out." 'Yellow' }
            continue
        }
        if ($sent[$file] -eq $export.At -and -not $Once) { continue }
        if (Send-Export $settings $export $file) { $sent[$file] = $export.At }
    }
    if ($Once) { break }
    Start-Sleep -Seconds $interval
}
