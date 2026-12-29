param(
    [string]$OutputDirectory = 'docs/evidence/obstacle-routes-rerun/standalone',
    [string]$SourceExe = '交付/蚊命倒计时-障碍路线加强版.exe',
    [string]$StandaloneDirectory = '.godot/standalone-obstacle-routes',
    [switch]$VerifyOpeningAndDeath
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$standalone = Join-Path $projectRoot $StandaloneDirectory
$evidence = if ([IO.Path]::IsPathRooted($OutputDirectory)) { $OutputDirectory } else { Join-Path $projectRoot $OutputDirectory }
$source = Join-Path $projectRoot $SourceExe
New-Item -ItemType Directory -Force -Path $standalone,$evidence | Out-Null
$standaloneExe = Join-Path $standalone 'MosquitoFinal.exe'
Copy-Item -LiteralPath $source -Destination $standaloneExe -Force
$env:APPDATA = Join-Path $projectRoot '.godot/sandbox-profile'
$env:LOCALAPPDATA = $env:APPDATA
function Run-MissionProcess([string]$ArgumentLine) {
    $process = Start-Process -FilePath $standaloneExe -ArgumentList $ArgumentLine -WorkingDirectory $standalone -WindowStyle Hidden -PassThru
    if (-not $process.WaitForExit(90000)) { $process.Kill(); throw 'Standalone process did not finish in 90 seconds.' }
    if ($process.ExitCode -ne 0) { throw "Standalone exit code: $($process.ExitCode)" }
    return $process.ExitCode
}
$runLog = Join-Path $evidence 'run-180frames.log'
$routeLog = Join-Path $evidence 'mission-route.log'
$runExit = Run-MissionProcess "--quit-after 180 --log-file `"$runLog`""
$startupErrors = @(Select-String -LiteralPath $runLog -Pattern '^\s*(SCRIPT ERROR|SHADER ERROR|ERROR):')
if ($startupErrors.Count -gt 0) { throw 'Standalone startup log contains errors.' }
$routeExit = Run-MissionProcess "--quit-after 6000 --fixed-fps 60 --log-file `"$routeLog`" -- --verify-mission-route --route-visual `"--output-dir=$evidence`""
$logs = @($runLog,$routeLog)
$extraChecks = [ordered]@{}
$extraShots = @()
if ($VerifyOpeningAndDeath) {
    $extraShots = @('intro-01','intro-02','intro-03','intro-04-briefing','death-result','death-restarted','07-dodge-warning','08-dodged')
    foreach ($suite in @(@{ Name='opening'; Action='opening'; MinChecks=12 }, @{ Name='death'; Action='mission-death'; MinChecks=9 })) {
        $extraLog = Join-Path $evidence ($suite.Name+'.log')
        $exitCode = Run-MissionProcess "--quit-after 2000 --fixed-fps 60 --log-file `"$extraLog`" -- --verify-$($suite.Action) --route-visual `"--output-dir=$evidence`""
        $logs += $extraLog
        $report = Get-Content -Raw -LiteralPath (Join-Path $evidence ($suite.Name+'-route-rendered.json')) | ConvertFrom-Json
        if ($report.failures -ne 0 -or -not $report.input_only -or $report.checks -lt $suite.MinChecks) { throw "Standalone $($suite.Name) verification failed." }
        $extraChecks[$suite.Name] = [ordered]@{Exit=$exitCode;Checks=$report.checks;Failures=$report.failures}
    }
}
$errors = @(Select-String -LiteralPath $logs -Pattern '^\s*(SCRIPT ERROR|SHADER ERROR|ERROR):')
if ($errors.Count -gt 0) { throw "Standalone logs contain $($errors.Count) errors. See $evidence" }
$names = @('01-briefing','02-sampling','03-target-carried','04-bed-rest-carrying','05-extraction-ready','06-success-result') + $extraShots
foreach ($name in $names) {
    $shot = Get-Item -LiteralPath (Join-Path $evidence ($name+'.png'))
    if ($shot.Length -lt 1024) { throw "Invalid screenshot: $name" }
}
$route = Get-Content -Raw -LiteralPath (Join-Path $evidence 'mission-route-rendered.json') | ConvertFrom-Json
if ($route.failures -ne 0 -or -not $route.input_only) { throw 'Normal input route failed.' }
if ($VerifyOpeningAndDeath -and $route.checks -lt 19) { throw 'Incomplete task 004 route.' }
$hash = (Get-FileHash -LiteralPath $standaloneExe).Hash
if ($hash -ne (Get-FileHash -LiteralPath $source).Hash) { throw 'Export copy hash mismatch.' }
$verification = [ordered]@{
    Date=(Get-Date -Format 'yyyy-MM-dd'); Engine='4.7.2.stable.official.ed1daf0bf'; Directory=$standalone
    DirectoryFiles=@(Get-ChildItem -LiteralPath $standalone -File | ForEach-Object Name)
    Bytes=(Get-Item -LiteralPath $source).Length; SHA256=$hash; Startup180Exit=$runExit; InputRouteExit=$routeExit
    LogErrors=$errors.Count; RouteChecks=$route.checks; RouteFailures=$route.failures; RouteFrames=$route.frames
    InputOnly=$route.input_only; Screenshots=$names; ExtraChecks=$extraChecks; Template='4.7.2.stable/windows_release_x86_64.exe'; EmbeddedPck=$true
}
$verification | ConvertTo-Json -Depth 5 | Set-Content -Encoding UTF8 (Join-Path (Split-Path $evidence -Parent) 'verification.json')
$verification | ConvertTo-Json -Depth 5

