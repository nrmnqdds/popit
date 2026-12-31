[CmdletBinding()]
param(
    [string]$MetaEditorPath = 'C:\Program Files\JustMarkets MetaTrader 5\MetaEditor64.exe'
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$compiler = (Resolve-Path -LiteralPath $MetaEditorPath).Path
$source = Join-Path $projectRoot 'Popit.mq5'
$binary = Join-Path $projectRoot 'Popit.ex5'
$log = Join-Path $projectRoot 'compile.log'
foreach ($oldFile in @($binary, $log)) {
    if (Test-Path -LiteralPath $oldFile) { Remove-Item -LiteralPath $oldFile -Force }
}
$arguments = '/compile:"' + $source + '" /log:"' + $log + '"'
$process = Start-Process -FilePath $compiler -ArgumentList $arguments -WindowStyle Hidden -PassThru
if (-not $process.WaitForExit(60000)) {
    throw 'MetaEditor has not finished after 60 seconds. Inspect its process and compile.log.'
}
if (-not (Test-Path -LiteralPath $log)) { throw 'MetaEditor did not produce compile.log.' }
$summary = Get-Content -Raw -LiteralPath $log
Write-Output $summary
if ([string]::IsNullOrWhiteSpace($summary) -or $summary -notmatch '(?im)Result:\s*(\d+) errors,\s*(\d+) warnings') {
    throw 'No compilation summary found.'
}
if ([int]$Matches[1] -ne 0 -or [int]$Matches[2] -ne 0) {
    throw 'The build requires zero errors and zero warnings.'
}
if (-not (Test-Path -LiteralPath $binary) -or (Get-Item -LiteralPath $binary).Length -eq 0) {
    throw 'MetaEditor did not generate a nonempty Popit.ex5.'
}
Write-Output "Built $binary"
