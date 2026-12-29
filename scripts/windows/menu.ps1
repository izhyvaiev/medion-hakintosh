# Start menu on the boot partition, run in Windows PowerShell as administrator. MACBOOT = plain FAT32 partition with the files of 5-stage.sh.
#   menu.ps1 check  -Drive M     compares the files, changes nothing
#   menu.ps1 test   -Drive M     shows the menu ONCE at the next restart
#   menu.ps1 always -Drive M     asks for the menu at every start. Only after "test" worked. See docs/boot-menu.md for BootNext
#   menu.ps1 off                 back to starting Windows directly
param([ValidateSet('check','test','always','off')][string]$Mode='check',[string]$Drive='M',[string]$Name='Medion start menu')
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')) { 'STOP: needs administrator'; return }
$id = $null; $cur = $null
foreach ($l in (bcdedit /enum firmware)) { if ($l -match '^\S+\s+(\{[0-9a-f-]{36}\})\s*$') { $cur=$Matches[1] } elseif ($cur -and $l -match ('\s'+[regex]::Escape($Name)+'\s*$')) { $id=$cur } }
if ($Mode -eq 'off') { bcdedit /deletevalue '{fwbootmgr}' bootsequence 2>$null; if ($id) { bcdedit /set '{fwbootmgr}' displayorder $id /remove }; bcdedit /set '{fwbootmgr}' displayorder '{bootmgr}' /addfirst; return }
$Drive=$Drive.TrimEnd(':'); $v=Get-Volume -DriveLetter $Drive -ErrorAction SilentlyContinue; $p=Get-Partition -DriveLetter $Drive -ErrorAction SilentlyContinue
if (-not $v -or $v.FileSystemLabel -ne 'MACBOOT' -or $v.FileSystem -ne 'FAT32') { 'STOP: the drive is not a FAT32 volume named MACBOOT'; return }
if ((Get-BitLockerVolume "${Drive}:").VolumeStatus -ne 'FullyDecrypted') { 'STOP: Windows has encrypted this partition, the firmware cannot read it'; return }
if ($p.GptType -eq '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}') { 'STOP: this is an EFI system partition; use a plain data partition'; return }
$bad=0; $n=0; Get-Content "${Drive}:\SHA256SUMS" | ForEach-Object { $h,$f=$_ -split '\s+\*?',2; $n++; if ((Get-FileHash -LiteralPath (Join-Path "${Drive}:\" $f)).Hash -ne $h) { $bad++; "DIFF $f" } }
"compared $n files, different: $bad"; if ($bad -or $n -lt 7) { 'STOP'; return }
"start entry: $(if ($id) { $id } else { 'none yet' })"; if ($Mode -eq 'check') { return }
if (-not $id) { $o = bcdedit /copy '{bootmgr}' /d $Name; $id=[regex]::Match("$o",'\{[0-9a-f-]{36}\}').Value; if (-not $id) { 'STOP: no start entry'; return } }
bcdedit /set $id device "partition=${Drive}:"; bcdedit /set $id path '\EFI\UniXNU\UniXNU.efi'
if ($Mode -eq 'always') { bcdedit /set '{fwbootmgr}' displayorder $id /addfirst } else { bcdedit /set '{fwbootmgr}' displayorder $id /remove 2>$null; bcdedit /set '{fwbootmgr}' displayorder '{bootmgr}' /addfirst }
bcdedit /set '{fwbootmgr}' bootsequence $id; bcdedit /enum '{fwbootmgr}'
