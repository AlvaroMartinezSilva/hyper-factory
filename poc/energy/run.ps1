param([Parameter(Mandatory=$true)][string]$FactorioExe, [string]$Scenario = 'units-delayed')
$ErrorActionPreference = 'Stop'
if ($Scenario -notmatch '^[a-z0-9-]+$') { throw 'Invalid scenario name' }
$run = Join-Path $PSScriptRoot ('runs/' + [guid]::NewGuid().ToString())
$mods = Join-Path $run 'mods'
$runtime = Join-Path $run 'runtime'
New-Item -ItemType Directory -Path $run, $runtime | Out-Null
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'mods') -Destination $mods -Recurse
$data = (Join-Path (Split-Path (Split-Path (Split-Path $FactorioExe))) 'data').Replace('\','/')
$config = Join-Path $run 'config.ini'
"[path]`nread-data=$data`nwrite-data=$($runtime.Replace('\','/'))`n" | Set-Content -LiteralPath $config -Encoding ASCII
$argsList = @('--config', ('"' + $config + '"'), '--mod-directory', ('"' + $mods + '"'), '--test-scenario', "hyper-energy-poc/$Scenario", '--test-ticks', '1000', '--disable-audio', '--no-log-rotation')
$proc = Start-Process -FilePath $FactorioExe -ArgumentList $argsList -WindowStyle Hidden -PassThru -Wait
$log = Get-Content -LiteralPath (Join-Path $runtime 'factorio-current.log')
$log | Select-String 'HYPER_|Test passed|Test failed'
Write-Output "Run artifacts: $run"
if ($proc.ExitCode -ne 0 -or -not ($log -match 'Test passed')) { exit 1 }
exit 0
