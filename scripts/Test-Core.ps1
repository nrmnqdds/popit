[CmdletBinding()]
param(
    [string]$CompilerPath = ''
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
if ($CompilerPath -eq '') {
    $tools = 'C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Tools\MSVC'
    $candidate = Get-ChildItem -LiteralPath $tools -Directory | Sort-Object Name -Descending | Select-Object -First 1
    $CompilerPath = Join-Path $candidate.FullName 'bin/Hostx64/x64/cl.exe'
}
$compiler = (Resolve-Path -LiteralPath $CompilerPath).Path
$build = Join-Path $projectRoot 'tests/.build'
New-Item -ItemType Directory -Path $build -Force | Out-Null
Push-Location $build
try {
    # The shared core needs no standard library. A minimal PE entry point avoids
    # requiring CRT/Windows SDK libraries just to run numeric assertions.
    & $compiler /nologo /GS- /W4 /WX /std:c++17 (Join-Path $projectRoot 'tests/core_tests.cpp') /Fe:core_tests.exe /link /NODEFAULTLIB /ENTRY:main /SUBSYSTEM:CONSOLE
    if ($LASTEXITCODE -ne 0) { throw 'Core test compilation failed.' }
    & (Join-Path $build 'core_tests.exe')
    if ($LASTEXITCODE -ne 0) { throw "Core calculation test $LASTEXITCODE failed (see Check/Near calls in core_tests.cpp)." }
    Write-Output 'All core calculation checks passed.'
} finally {
    Pop-Location
}
