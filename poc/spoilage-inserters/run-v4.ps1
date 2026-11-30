param(
  [Parameter(Mandatory=$true)][string]$FactorioExe,
  [ValidateSet('inserters-v4')][string]$Scenario = 'inserters-v4'
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$run = Join-Path $root ('runs/' + [guid]::NewGuid().ToString())
$mods = Join-Path $run 'mods'
$runtime = Join-Path $run 'runtime'
New-Item -ItemType Directory -Path $mods, $runtime | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'mod') -Destination (Join-Path $mods 'hyper-spoilage-inserters_0.0.1') -Recurse
'{"mods":[{"name":"base","enabled":true},{"name":"hyper-spoilage-inserters","enabled":true}]}' | Set-Content -LiteralPath (Join-Path $mods 'mod-list.json') -Encoding UTF8
$data = (Join-Path (Split-Path (Split-Path (Split-Path $FactorioExe))) 'data').Replace('\','/')
$config = Join-Path $run 'config.ini'
"[path]`nread-data=$data`nwrite-data=$($runtime.Replace('\','/'))`n" | Set-Content -LiteralPath $config -Encoding ASCII
$argsList = @('--config', ('"' + $config + '"'), '--mod-directory', ('"' + $mods + '"'), '--test-scenario', "hyper-spoilage-inserters/$Scenario", '--test-ticks', '600', '--disable-audio', '--no-log-rotation')
$proc = Start-Process -FilePath $FactorioExe -ArgumentList $argsList -WindowStyle Hidden -PassThru -Wait
$log = Get-Content -LiteralPath (Join-Path $runtime 'factorio-current.log')
$log | Select-String 'HYPER_INSERTER|Test passed|Test failed'
Write-Output "Run artifacts: $run"
if ($proc.ExitCode -ne 0 -or -not ($log -match 'Test passed')) { exit 1 }
exit 0
