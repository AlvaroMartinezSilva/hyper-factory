param(
  [Parameter(Mandatory=$true)][string]$FactorioExe,
  [string]$InstalledMods = (Join-Path $env:APPDATA 'Factorio/mods')
)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$run = Join-Path $root ("runs/" + [guid]::NewGuid().ToString())
$mods = Join-Path $run 'mods'
$writeData = Join-Path $run 'runtime'
New-Item -ItemType Directory -Path $mods, $writeData | Out-Null
$names = @('pymodpack','pyalienlife','pyalienlifegraphics','pyalienlifegraphics2','pyalienlifegraphics3','pyalternativeenergy','pyalternativeenergygraphics','pycoalprocessing','pycoalprocessinggraphics','pyfusionenergy','pyfusionenergygraphics','pyhightech','pyhightechgraphics','pyindustry','pyindustrygraphics','pypetroleumhandling','pypetroleumhandlinggraphics','pypostprocessing','pyrawores','pyraworesgraphics','enable-all-feature-flags','cargo-bays-and-unloaders')
$expected = @{}
Get-Content -LiteralPath (Join-Path $root '../py/versions.sha256') | ForEach-Object {
  if ($_ -match '^([a-fA-F0-9]{64})\s+(.+)$') { $expected[$Matches[2]] = $Matches[1].ToLowerInvariant() }
}
foreach ($name in $names) {
  $files = @(Get-ChildItem -LiteralPath $InstalledMods -File | Where-Object { $_.Name -match ('^' + [regex]::Escape($name) + '_[^_]+\.zip$') })
  if ($files.Count -ne 1) { throw "Expected exactly one installed archive for $name; found $($files.Count)" }
  $file = $files[0]
  if (-not $expected.ContainsKey($file.Name) -or (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant() -ne $expected[$file.Name]) { throw "Unexpected archive or checksum: $($file.Name)" }
  Copy-Item -LiteralPath $file.FullName -Destination $mods
}
Copy-Item -LiteralPath (Join-Path $root 'mod/hf-py-modules-poc_0.0.1') -Destination $mods -Recurse
Get-ChildItem -LiteralPath $mods -Filter '*.zip' | Sort-Object Name | Get-FileHash -Algorithm SHA256 | Format-Table -AutoSize | Out-String -Width 400 | Set-Content -LiteralPath (Join-Path $run 'sha256.txt') -Encoding UTF8
$entries = @(@{name='base';enabled=$true},@{name='space-age';enabled=$false})
$entries += @($names | ForEach-Object { @{name=$_;enabled=$true} })
$entries += @{name='hf-py-modules-poc';enabled=$true}
@{mods=$entries} | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $mods 'mod-list.json') -Encoding UTF8
$data = (Join-Path (Split-Path (Split-Path (Split-Path $FactorioExe))) 'data').Replace('\','/')
$config = Join-Path $run 'config.ini'
"[path]`nread-data=$data`nwrite-data=$($writeData.Replace('\','/'))`n" | Set-Content -LiteralPath $config -Encoding ASCII
$argumentList = @('--config', ('"' + $config + '"'), '--mod-directory', ('"' + $mods + '"'), '--test-scenario', 'hf-py-modules-poc/py-modules-3', '--disable-audio', '--no-log-rotation')
Write-Output "Run artifacts: $run"
$proc = Start-Process -FilePath $FactorioExe -ArgumentList $argumentList -WindowStyle Hidden -PassThru -Wait
$log = Get-Content -LiteralPath (Join-Path $writeData 'factorio-current.log')
$log | Select-String 'HF_PY_MODULES|Test passed|Test failed|Error'
if ($proc.ExitCode -ne 0 -or -not ($log -match 'Test passed') -or -not ($log -match 'HF_PY_MODULES result')) { exit 1 }
exit 0
