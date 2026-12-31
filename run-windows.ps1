[CmdletBinding()]
param(
    [ValidateSet('Run', 'Init', 'Sample', 'Report', 'Verify', 'Deploy', 'Check')]
    [string]$Action = 'Run',
    [string]$Distro = 'Ubuntu-22.04',
    [ValidateRange(1, 1000000)]
    [int]$Lines = 100000,
    [ValidateRange(1, 10000)]
    [int]$Top = 10
)
$ErrorActionPreference = 'Stop'
$OutputEncoding = New-Object System.Text.UTF8Encoding($false)
[Console]::OutputEncoding = $OutputEncoding
if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
    Write-Error 'WSL is missing. Install WSL 2 and Ubuntu-22.04 first; see START-HERE.txt.'
    exit 1
}
# Pass paths as separate arguments, never interpolate paths into shell code.
$LinuxRoot = & wsl.exe -d $Distro --exec wslpath -a $PSScriptRoot
if ($LASTEXITCODE -ne 0 -or -not $LinuxRoot) {
    Write-Error 'Cannot access this project in WSL. Check the distro with wsl -l -v.'
    exit 1
}
$LinuxRoot = ($LinuxRoot -join "`n").Trim()
function Invoke-ProjectScript {
    param([string]$Script, [string[]]$ScriptArgs)
    & wsl.exe -d $Distro --exec bash "$LinuxRoot/$Script" @ScriptArgs
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
switch ($Action) {
    'Deploy' { Invoke-ProjectScript -Script 'deploy.sh' -ScriptArgs @() }
    'Check' { Invoke-ProjectScript -Script 'check.sh' -ScriptArgs @() }
    'Init' { Invoke-ProjectScript -Script 'init.sh' -ScriptArgs @('--local') }
    'Sample' { Invoke-ProjectScript -Script 'scripts/generate-sample.sh' -ScriptArgs @('--lines', "$Lines") }
    'Report' { Invoke-ProjectScript -Script 'analyze.sh' -ScriptArgs @('--log', "$LinuxRoot/data/logs/access.log", '--top', "$Top") }
    'Verify' { Invoke-ProjectScript -Script 'scripts/verify.sh' -ScriptArgs @() }
    'Run' {
        Invoke-ProjectScript -Script 'init.sh' -ScriptArgs @('--local')
        Invoke-ProjectScript -Script 'scripts/generate-sample.sh' -ScriptArgs @('--lines', "$Lines")
        Invoke-ProjectScript -Script 'analyze.sh' -ScriptArgs @('--log', "$LinuxRoot/data/logs/access.log", '--top', "$Top")
    }
}
Write-Host "Done. Reports: $PSScriptRoot\out"
