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
foreach ($name in $names) {
  $files = @(Get-ChildItem -LiteralPath $InstalledMods -File | Where-Object { $_.Name -match ('^' + [regex]::Escape($name) + '_[^_]+\.zip$') })
  if ($files.Count -ne 1) { throw "Expected exactly one installed archive for $name; found $($files.Count)" }
  Copy-Item -LiteralPath $files[0].FullName -Destination $mods
}
Copy-Item -LiteralPath (Join-Path $root 'mod/hf-turd-persistence_0.0.1') -Destination $mods -Recurse
Get-ChildItem -LiteralPath $mods -Filter '*.zip' | Sort-Object Name | Get-FileHash -Algorithm SHA256 | Format-Table -AutoSize | Out-String -Width 400 | Set-Content -LiteralPath (Join-Path $run 'sha256.txt') -Encoding UTF8
$entries = @(@{name='base';enabled=$true},@{name='space-age';enabled=$false})
$entries += @($names | ForEach-Object { @{name=$_;enabled=$true} })
$entries += @{name='hf-turd-persistence';enabled=$true}
@{mods=$entries} | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $mods 'mod-list.json') -Encoding UTF8
$data = (Join-Path (Split-Path (Split-Path (Split-Path $FactorioExe))) 'data').Replace('\','/')
$config = Join-Path $run 'config.ini'
"[path]`nread-data=$data`nwrite-data=$($writeData.Replace('\','/'))`n" | Set-Content -LiteralPath $config -Encoding ASCII
New-Item -ItemType Directory -Path (Join-Path $writeData 'saves') | Out-Null
Write-Output "Run artifacts: $run"
$settings=Join-Path $run 'server-settings.json'
$server = Get-Content -LiteralPath (Join-Path $data 'server-settings.example.json') -Raw | ConvertFrom-Json
$server.name='HF PoC'; $server.visibility.public=$false; $server.visibility.lan=$false; $server.require_user_verification=$false; $server.auto_pause=$false
$server | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $settings -Encoding UTF8
$args1 = @('--server-settings', ('"' + $settings + '"'), '--config', ('"' + $config + '"'), '--mod-directory', ('"' + $mods + '"'), '--start-server-load-scenario', 'hf-turd-persistence/server', '--port', '0', '--disable-audio', '--no-log-rotation')
$p1=Start-Process -FilePath $FactorioExe -ArgumentList $args1 -WindowStyle Hidden -PassThru
$save=Join-Path $writeData 'saves/hf-turd-persistence.zip'
$log=Join-Path $writeData 'factorio-current.log'
$deadline=[DateTime]::UtcNow.AddSeconds(90)
$complete=$false
while ([DateTime]::UtcNow -lt $deadline) {
 if ($p1.HasExited) { break }
 if ((Test-Path -LiteralPath $log) -and (Test-Path -LiteralPath $save)) {
   $lines=Get-Content -LiteralPath $log -ErrorAction SilentlyContinue
   if ($lines -match 'Saving finished') { $complete=$true; break }
 }
 Start-Sleep -Seconds 1
}
if (-not $p1.HasExited) { Stop-Process -Id $p1.Id }
if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log | Select-String 'HF_PERSIST|Saving finished|Error' }
if (-not $complete) { throw 'Server did not complete the isolated save; inspect retained logs.' }
$write2=Join-Path $run 'verify-runtime'
New-Item -ItemType Directory -Path $write2 | Out-Null
$config2=Join-Path $run 'verify-config.ini'
"[path]`nread-data=$data`nwrite-data=$($write2.Replace('\','/'))`n" | Set-Content -LiteralPath $config2 -Encoding ASCII
$args2 = @('--config', ('"' + $config2 + '"'), '--mod-directory', ('"' + $mods + '"'), '--test-save', ('"' + $save + '"'), '--test-arg', 'verify', '--disable-audio', '--no-log-rotation')
$p2=Start-Process -FilePath $FactorioExe -ArgumentList $args2 -WindowStyle Hidden -PassThru -Wait
Get-Content -LiteralPath (Join-Path $write2 'factorio-current.log') | Select-String 'HF_PERSIST|Test passed|Test failed|Error'
exit $p2.ExitCode
