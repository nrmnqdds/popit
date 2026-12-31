[CmdletBinding()]
param(
    [string]$MetaTraderRoot = 'C:\Program Files\JustMarkets MetaTrader 5'
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
# Always create a fresh portable terminal. Never read/copy a user's data folder,
# account configuration, credentials, or live chart profiles.
$runRoot = Join-Path $projectRoot ('artifacts/panel-runtime-' + [guid]::NewGuid().ToString('N'))
$compiler = Join-Path $MetaTraderRoot 'MetaEditor64.exe'
$terminal = Join-Path $MetaTraderRoot 'terminal64.exe'
foreach ($required in @($compiler, $terminal, (Join-Path $MetaTraderRoot 'Bases/Default'), (Join-Path $MetaTraderRoot 'Profiles/Charts/Default/chart01.chr'))) {
    if (!(Test-Path -LiteralPath $required)) { throw "Required stock MT5 file missing: $required" }
}
New-Item -ItemType Directory -Path "$runRoot/MQL5/Scripts", "$runRoot/MQL5/Indicators", "$runRoot/MQL5/Profiles/Templates", "$runRoot/Bases" -Force | Out-Null
Copy-Item -LiteralPath $terminal -Destination $runRoot
Copy-Item -LiteralPath (Join-Path $MetaTraderRoot 'Bases/Default') -Destination "$runRoot/Bases" -Recurse
Copy-Item -LiteralPath (Join-Path $MetaTraderRoot 'Profiles') -Destination "$runRoot/MQL5" -Recurse -Force

foreach ($testName in @('PanelLifecycle', 'PanelRuntimeIndicator')) {
    $source = Join-Path $projectRoot "tests/$testName.mq5"
    $binary = Join-Path $projectRoot "tests/$testName.ex5"
    $log = Join-Path $runRoot "$testName-compile.log"
    # Some MetaEditor launches return an empty log; retry that specific case once.
    for ($attempt = 0; $attempt -lt 2; $attempt++) {
        if (Test-Path -LiteralPath $binary) { Remove-Item -LiteralPath $binary }
        if (Test-Path -LiteralPath $log) { Remove-Item -LiteralPath $log }
        $process = Start-Process -FilePath $compiler -ArgumentList ('/compile:"' + $source + '" /log:"' + $log + '"') -WindowStyle Hidden -PassThru
        if (!$process.WaitForExit(20000)) { throw 'Test compilation timed out.' }
        $summary = if (Test-Path -LiteralPath $log) { Get-Content -Raw -LiteralPath $log } else { '' }
        if (![string]::IsNullOrWhiteSpace($summary)) { break }
    }
    if ($summary -notmatch '(?im)Result:\s*0 errors,\s*0 warnings' -or !(Test-Path -LiteralPath $binary)) {
        throw "Test compilation failed. See $log`n$summary"
    }
    $destination = if ($testName -eq 'PanelLifecycle') { "$runRoot/MQL5/Scripts" } else { "$runRoot/MQL5/Indicators" }
    Copy-Item -LiteralPath $binary -Destination $destination
}

$stockChart = Get-Content -Raw -LiteralPath (Join-Path $MetaTraderRoot 'Profiles/Charts/Default/chart01.chr')
# Retain only the stock price indicator; no EAs, existing indicators or objects.
$stockChart = [regex]::Replace($stockChart, '(?s)<expert>.*?</expert>|<object>.*?</object>', '')
$stockChart = [regex]::Replace($stockChart, '(?s)<indicator>\s*name=Custom Indicator.*?</indicator>', '')
$indicator = "<indicator>`r`nname=Custom Indicator`r`npath=Indicators\PanelRuntimeIndicator.ex5`r`napply=0`r`n</indicator>`r`n"
$secondIndicator = $indicator.Replace('</indicator>', "<inputs>`r`nInpLeft=400`r`n</inputs>`r`n</indicator>")
$stockChart.Replace('</window>', $indicator + '</window>') | Set-Content -LiteralPath "$runRoot/MQL5/Profiles/Templates/PanelLifecycle.tpl"
$stockChart.Replace('</window>', $indicator + $secondIndicator + '</window>') | Set-Content -LiteralPath "$runRoot/MQL5/Profiles/Templates/PanelMultiple.tpl"
@'
[Common]
Login=0
KeepPrivate=0
NewsEnable=0
[Experts]
Enabled=0
AllowLiveTrading=0
AllowDllImport=0
[StartUp]
Script=PanelLifecycle
Symbol=EURUSD
Period=M1
ShutdownTerminal=1
'@ | Set-Content -LiteralPath "$runRoot/tests.ini"
$process = Start-Process -FilePath "$runRoot/terminal64.exe" -ArgumentList @('/portable', ('/config:"' + $runRoot + '\tests.ini"')) -WindowStyle Hidden -PassThru
if (!$process.WaitForExit(45000)) {
    # Terminate only the disposable terminal started by this script.
    if ($process.Path -eq (Join-Path $runRoot 'terminal64.exe')) { Stop-Process -Id $process.Id }
    throw "Panel runtime tests timed out. Logs: $runRoot"
}
$report = Join-Path $runRoot 'MQL5/Files/panel-results.txt'
if (!(Test-Path -LiteralPath $report)) { throw "Panel tests did not produce a report. Logs: $runRoot" }
$results = Get-Content -Raw -LiteralPath $report
Write-Output $results
if ($results -notmatch 'RESULT \d+ checks, 0 failures') { throw "Panel regression tests failed. See $report" }
Write-Output "Native MT5 runtime report: $report"
