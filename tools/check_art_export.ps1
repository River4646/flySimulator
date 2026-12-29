param([string]$OutputDirectory = 'docs/evidence/001C-20261108/export/standalone')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$standalone = Join-Path $projectRoot '.godot/standalone-art-001C'
$evidence = if ([IO.Path]::IsPathRooted($OutputDirectory)) { $OutputDirectory } else { Join-Path $projectRoot $OutputDirectory }
$source = Join-Path $projectRoot '交付/蚊命倒计时-美术检查版.exe'
New-Item -ItemType Directory -Force -Path $standalone,$evidence | Out-Null
$standaloneExe = Join-Path $standalone 'ArtCheck.exe'
Copy-Item -LiteralPath $source -Destination $standaloneExe -Force
$env:APPDATA = Join-Path $projectRoot '.godot/sandbox-profile'
$env:LOCALAPPDATA = $env:APPDATA
function Run-ArtProcess([string]$ArgumentLine) {
    $process = Start-Process -FilePath $standaloneExe -ArgumentList $ArgumentLine -WorkingDirectory $standalone -WindowStyle Hidden -PassThru
    if (-not $process.WaitForExit(25000)) { throw 'Standalone process did not finish in 25 seconds.' }
    if ($process.ExitCode -ne 0) { throw "Standalone exit code: $($process.ExitCode)" }
    return $process.ExitCode
}
$runLog = Join-Path $evidence 'run-180frames.log'
$galleryLog = Join-Path $evidence 'gallery.log'
$runExit = Run-ArtProcess "--quit-after 180 --log-file `"$runLog`""
$galleryExit = Run-ArtProcess "--quit-after 600 --log-file `"$galleryLog`" -- --capture-gallery `"--output-dir=$evidence`""
$errors = @(Select-String -LiteralPath $runLog,$galleryLog -Pattern '^\s*(SCRIPT ERROR|SHADER ERROR|ERROR):')
if ($errors.Count -gt 0) { throw "Standalone logs contain $($errors.Count) errors. See $evidence" }
$galleryNames = @('opening','room-overview','person-forearm','window-low','door-wardrobe')
foreach ($name in $galleryNames) {
    $shot = Get-Item -LiteralPath (Join-Path $evidence ($name+'.png'))
    if ($shot.Length -lt 1024) { throw "Invalid screenshot: $name" }
}
if (-not (Select-String -LiteralPath $galleryLog -SimpleMatch 'ART_GALLERY return_to_play=true')) { throw 'Showcase did not restore play.' }
$hash = (Get-FileHash -LiteralPath $standaloneExe).Hash
if ($hash -ne (Get-FileHash -LiteralPath $source).Hash) { throw 'Export copy hash mismatch.' }
$verification = [ordered]@{
    Date='2026-11-08'; Engine='4.7.2.stable.official.ed1daf0bf'; Directory=$standalone
    DirectoryFiles=@(Get-ChildItem -LiteralPath $standalone -File | ForEach-Object Name)
    Bytes=(Get-Item -LiteralPath $source).Length; SHA256=$hash; Startup180Exit=$runExit; GalleryExit=$galleryExit
    LogErrors=$errors.Count; Gallery=$galleryNames; Template='4.7.2.stable/windows_release_x86_64.exe'; EmbeddedPck=$true
}
$verification | ConvertTo-Json -Depth 5 | Set-Content -Encoding UTF8 (Join-Path (Split-Path $evidence -Parent) 'verification.json')
$verification | ConvertTo-Json -Depth 5
