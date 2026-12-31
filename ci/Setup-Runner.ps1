# Run elevated on the existing Candlestix Windows VM. The registration token
# must be supplied through POPIT_RUNNER_TOKEN and is never persisted by this script.
[CmdletBinding()]
param(
    [string]$ExistingRoot = 'C:\CandlestixRunner',
    [string]$RunnerRoot = 'C:\PopitRunner'
)
$ErrorActionPreference = 'Stop'
if (!$env:POPIT_RUNNER_TOKEN) { throw 'POPIT_RUNNER_TOKEN is required.' }
if (Test-Path -LiteralPath (Join-Path $RunnerRoot 'agent/.runner')) {
    throw 'Popit runner is already configured; inspect its service instead of replacing it.'
}
$agent = Join-Path $RunnerRoot 'agent'
New-Item -ItemType Directory -Path $agent -Force | Out-Null
# Copy the runner distribution only. Never copy credentials or checkout state.
foreach ($directory in @('bin', 'externals')) {
    Copy-Item -LiteralPath (Join-Path $ExistingRoot "agent/$directory") -Destination $agent -Recurse -Force
}
Get-ChildItem -LiteralPath (Join-Path $ExistingRoot 'agent') -File |
    Where-Object { !$_.Name.StartsWith('.') } |
    Copy-Item -Destination $agent -Force
Copy-Item -LiteralPath (Join-Path $ExistingRoot 'toolchain') -Destination $RunnerRoot -Recurse -Force
$gitDirectory = Join-Path $ExistingRoot 'tools/git/cmd'
if (!(Test-Path -LiteralPath (Join-Path $gitDirectory 'git.exe'))) { throw 'Existing isolated Git is missing.' }
$env:PATH = "$gitDirectory;$env:PATH"
$gitDirectory | Set-Content -LiteralPath (Join-Path $agent '.path') -Encoding utf8
Push-Location $agent
try {
    & .\config.cmd --unattended --url https://github.com/nrmnqdds/popit `
        --token $env:POPIT_RUNNER_TOKEN --name popit-vm --labels popit `
        --work _work --runasservice --windowslogonaccount 'NT AUTHORITY\NETWORK SERVICE'
    if ($LASTEXITCODE -ne 0) { throw 'Runner registration failed.' }
} finally {
    Remove-Item Env:POPIT_RUNNER_TOKEN -ErrorAction SilentlyContinue
    Pop-Location
}
