# Copies this laptop's own Qualcomm firmware out of Windows' driver store (read only there). For your own use: do not publish these files.
#   get-firmware.ps1 -To C:\medion-mac\firmware
param([Parameter(Mandatory)][string]$To)
$need='qcadsp8380.mbn','adsp_dtbs.elf','qccdsp8380.mbn','cdsp_dtbs.elf','qcvss8380.mbn','qcdxkmsuc8380.mbn','adspr.jsn','adsps.jsn','adspua.jsn','battmgr.jsn','cdspr.jsn'
New-Item -ItemType Directory -Force $To | Out-Null; $missing=0
$all=Get-ChildItem "$env:SystemRoot\System32\DriverStore\FileRepository" -Directory -Filter '*8380*' | Get-ChildItem -Recurse -File -ErrorAction SilentlyContinue
foreach ($n in $need) {
  $f=@($all | Where-Object Name -eq $n | Sort-Object LastWriteTime -Descending)
  if (-not $f) { "MISSING $n"; $missing++; continue }
  Copy-Item -LiteralPath $f[0].FullName (Join-Path $To $n) -Force
  $k=@($f | ForEach-Object { (Get-FileHash -LiteralPath $_.FullName).Hash } | Select-Object -Unique).Count
  "{0,-22} {1,10} bytes  {2}{3}" -f $n,$f[0].Length,$f[0].Directory.Name.Split('_')[0],$(if ($k -gt 1) { "   ($k different versions, newest taken)" })
}
if ($missing) { "STOPPED: $missing files missing" } else { "RESULT: all $($need.Count) files copied to $To" }
