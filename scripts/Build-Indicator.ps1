[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$MetaEditorPath,
    [Parameter(Mandatory)][string]$IncludeRoot,
    [string]$OutputDirectory = (Join-Path (Split-Path $PSScriptRoot -Parent) 'artifacts')
)

$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$version = (Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'version.txt')).Trim()
if ($version -notmatch '^(\d+)\.(\d+)\.(\d+)$') { throw 'version.txt must contain a stable semantic version.' }
$major = [int]$Matches[1]
$minor = [int]$Matches[2]
$source = Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'Popit.mq5')
if ($source -notmatch '#define POPIT_VERSION_MAJOR "(\d+)"' -or [int]$Matches[1] -ne $major) {
    throw 'The indicator major version does not match version.txt.'
}
if ($source -notmatch '#define POPIT_VERSION_MINOR "(\d+)"' -or [int]$Matches[1] -ne $minor) {
    throw 'The indicator minor version does not match version.txt.'
}
if (-not $source.Contains('#property description "Popit v' + $version + '"')) {
    throw 'The full indicator release version does not match version.txt.'
}

$compiler = (Resolve-Path -LiteralPath $MetaEditorPath).Path
$includes = (Resolve-Path -LiteralPath $IncludeRoot).Path
$output = [IO.Path]::GetFullPath($OutputDirectory)
$staging = Join-Path $output 'source'
New-Item -ItemType Directory -Path $staging -Force | Out-Null
$stagedSource = Join-Path $staging 'Popit.mq5'
$stagedBinary = Join-Path $staging 'Popit.ex5'
$log = Join-Path $output 'compile.log'
$binary = Join-Path $output 'Popit.ex5'
# A failed compiler must never pass because an earlier build left a binary or log.
foreach ($oldFile in @($stagedBinary, $log, $binary)) {
    if (Test-Path -LiteralPath $oldFile) { Remove-Item -LiteralPath $oldFile -Force }
}
Copy-Item -LiteralPath (Join-Path $projectRoot 'Popit.mq5') -Destination $stagedSource
Copy-Item -LiteralPath (Join-Path $projectRoot 'PopitCore.mqh') -Destination $staging
$arguments = '/compile:"' + $stagedSource + '" /include:"' + $includes + '" /log:"' + $log + '"'
$process = Start-Process -FilePath $compiler -ArgumentList $arguments -WindowStyle Hidden -PassThru
if (-not $process.WaitForExit(120000)) {
    Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue
    throw 'MetaEditor did not finish within two minutes.'
}
if (-not (Test-Path -LiteralPath $log)) { throw 'MetaEditor did not produce a compilation log.' }
$logText = Get-Content -Raw -LiteralPath $log
Write-Host $logText
if ([string]::IsNullOrWhiteSpace($logText) -or $logText -notmatch '(?im)(?:result:?\s*)?(\d+) errors,\s*(\d+) warnings') {
    throw 'No compiler summary found in the log.'
}
if ([int]$Matches[1] -ne 0 -or [int]$Matches[2] -ne 0) {
    throw 'Compilation must finish with zero errors and zero warnings.'
}
if (-not (Test-Path -LiteralPath $stagedBinary) -or (Get-Item -LiteralPath $stagedBinary).Length -eq 0) {
    throw 'The compiler did not generate a nonempty Popit.ex5.'
}
Move-Item -LiteralPath $stagedBinary -Destination $binary
$sha256 = (Get-FileHash -LiteralPath $binary -Algorithm SHA256).Hash.ToLowerInvariant()
"$sha256  Popit.ex5" | Out-File -LiteralPath ($binary + '.sha256') -Encoding ascii
$commit = git -C $projectRoot rev-parse HEAD
if ($LASTEXITCODE -ne 0) { throw 'Could not determine the source commit.' }
[ordered]@{
    version = $version
    commit = $commit.Trim()
    compilerVersion = (Get-Item -LiteralPath $compiler).VersionInfo.FileVersion
    compilerSha256 = (Get-FileHash -LiteralPath $compiler -Algorithm SHA256).Hash.ToLowerInvariant()
    coreSha256 = (Get-FileHash -LiteralPath (Join-Path $projectRoot 'PopitCore.mqh') -Algorithm SHA256).Hash.ToLowerInvariant()
    sha256 = $sha256
} | ConvertTo-Json | Out-File -LiteralPath (Join-Path $output 'build-info.json') -Encoding utf8
Write-Host "Built Popit $version ($sha256)."
