[CmdletBinding()]
param([string]$ToolchainRoot = 'C:\PopitRunner\toolchain')

$ErrorActionPreference = 'Stop'
$compiler = Join-Path $ToolchainRoot 'MetaEditor64.exe'
$includeRoot = Join-Path $ToolchainRoot 'MQL5'
foreach ($required in @($compiler, (Join-Path $includeRoot 'Include/Canvas/Canvas.mqh'))) {
    if (-not (Test-Path -LiteralPath $required)) { throw "Runner toolchain is missing: $required" }
}
Write-Host ('MetaEditor version: ' + (Get-Item -LiteralPath $compiler).VersionInfo.FileVersion)
if ($env:GITHUB_OUTPUT) {
    "metaeditor=$compiler" | Out-File -LiteralPath $env:GITHUB_OUTPUT -Encoding utf8 -Append
    "include_root=$includeRoot" | Out-File -LiteralPath $env:GITHUB_OUTPUT -Encoding utf8 -Append
}
