# Daily check of the event dates from the owner's PC (Windows Task Scheduler, "KC Prime calendar check").
# Since 2026-11-28 BLS and FRED refuse GitHub's servers but answer a home connection. This runs build_calendar.py here,
# records the result in calendar-service/verified/pc-check.txt (with any newly verified dates) and pushes it; the push starts
# the cloud job, which publishes the verified dates and passes on this check's warnings. If this hasn't run for 4 days, the
# cloud job sends the team an alert again.
#   Run by hand:  powershell -ExecutionPolicy Bypass -File calendar-service\pc_check.ps1
$ErrorActionPreference = "Stop"
$repo = Split-Path -Parent $PSScriptRoot
$git = "C:\Program Files\Git\cmd\git.exe"
$logDir = Join-Path $env:LOCALAPPDATA "KCPrimeCalendar"
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir "pc_check.log"
function Write-Log($text) { Add-Content -Path $log -Value ("{0:yyyy-MM-dd HH:mm:ss}  {1}" -f (Get-Date), $text) -Encoding utf8 }

try {
    Set-Location $repo
    & $git pull --rebase --quiet origin main
    if ($LASTEXITCODE -ne 0) { throw "git pull failed" }

    $python = (Get-Command python -ErrorAction Stop).Source
    $out = Join-Path $env:TEMP "kcprime-calendar-pc"
    $result = & $python -I calendar-service\build_calendar.py --pc-check --output-dir $out 2>&1
    $code = $LASTEXITCODE
    $result | ForEach-Object { Write-Log "  $_" }
    if (-not (Test-Path calendar-service\verified\pc-check.txt)) { throw "build_calendar.py wrote no pc-check.txt (exit $code)" }

    & $git add calendar-service/verified
    & $git diff --cached --quiet
    if ($LASTEXITCODE -eq 0) { Write-Log "nothing to send"; exit 0 }
    & $git commit --quiet -m "Home PC check of the event dates"
    if ($LASTEXITCODE -ne 0) { throw "git commit failed" }
    & $git push --quiet origin HEAD:main
    if ($LASTEXITCODE -ne 0) {
        & $git pull --rebase --quiet origin main
        & $git push --quiet origin HEAD:main
        if ($LASTEXITCODE -ne 0) { throw "git push failed" }
    }
    $warn = (Select-String -Path calendar-service\verified\pc-check.txt -Pattern '^Warnings=(\d+)').Matches[0].Groups[1].Value
    Write-Log "sent (warnings: $warn)"
} catch {
    Write-Log "FAILED: $_"
    exit 1
}
