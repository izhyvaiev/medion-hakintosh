# Copies a folder made by 5-stage.sh to the boot partition and compares every file. The menu file goes last, so an interrupted copy leaves the old menu working.
#   update.ps1 -Source C:\path\stage -Target M:\
param([Parameter(Mandatory)][string]$Source,[Parameter(Mandatory)][string]$Target)
if (-not (Test-Path -LiteralPath "$Source\SHA256SUMS") -or -not (Test-Path -LiteralPath $Target)) { 'STOP: folder missing'; return }
$menu=Join-Path $Target 'EFI\UniXNU\unixnu.toml'; if (Test-Path -LiteralPath $menu) { Copy-Item -LiteralPath $menu "$menu.previous" -Force }
$list=@(Get-Content "$Source\SHA256SUMS" | ForEach-Object { $h,$f=$_ -split '\s+\*?',2; [pscustomobject]@{h=$h;f=$f.TrimStart('.','/')} } | Sort-Object { $_.f -like '*unixnu.toml' }); $bad=0
foreach ($x in $list) { $s=Join-Path $Source $x.f; $t=Join-Path $Target $x.f
  if ((Get-FileHash -LiteralPath $s).Hash -ne $x.h) { "STOP: source changed $($x.f)"; return }
  if ((Test-Path -LiteralPath $t) -and (Get-FileHash -LiteralPath $t).Hash -eq $x.h) { continue }
  New-Item -ItemType Directory -Force (Split-Path $t) | Out-Null; Copy-Item -LiteralPath $s "$t.new" -Force
  if ((Get-FileHash -LiteralPath "$t.new").Hash -ne $x.h) { Remove-Item -LiteralPath "$t.new"; "STOP: copy differs $($x.f)"; return }
  Move-Item -LiteralPath "$t.new" $t -Force; "updated $($x.f)" }
Copy-Item -LiteralPath "$Source\SHA256SUMS" (Join-Path $Target 'SHA256SUMS') -Force
foreach ($x in $list) { if ((Get-FileHash -LiteralPath (Join-Path $Target $x.f)).Hash -ne $x.h) { $bad++; "DIFF $($x.f)" } }
if ($Target -match '^([A-Za-z]):') { Write-VolumeCache -DriveLetter $Matches[1] }; "compared $($list.Count) files, different: $bad"
