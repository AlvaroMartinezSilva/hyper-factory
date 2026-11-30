param(
  [Parameter(Mandatory=$true)][string]$FactorioExe
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$run = Join-Path $root ("runs/" + [guid]::NewGuid().ToString())
$mods = Join-Path $run 'mods'
$writeData = Join-Path $run 'runtime'
New-Item -ItemType Directory -Path $mods, $writeData | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'mods/hf-fluid_0.0.1') -Destination $mods -Recurse
'{"mods":[{"name":"base","enabled":true},{"name":"hf-fluid","enabled":true}]}' | Set-Content -LiteralPath (Join-Path $mods 'mod-list.json') -Encoding UTF8
$data = (Join-Path (Split-Path (Split-Path (Split-Path $FactorioExe))) 'data').Replace('\','/')
$write = $writeData.Replace('\','/')
$config = Join-Path $run 'config.ini'
"[path]`nread-data=$data`nwrite-data=$write`n" | Set-Content -LiteralPath $config -Encoding ASCII
$argumentList = @('--config', ('"' + $config + '"'), '--mod-directory', ('"' + $mods + '"'), '--test-scenario', 'hf-fluid/fluid-v2', '--disable-audio', '--no-log-rotation')
$proc = Start-Process -FilePath $FactorioExe -ArgumentList $argumentList -WindowStyle Hidden -PassThru -Wait
Get-Content -LiteralPath (Join-Path $writeData 'factorio-current.log') | Select-String 'HF_FLUID|Test passed|Test failed'
Write-Output "Run artifacts: $run"
exit $proc.ExitCode
