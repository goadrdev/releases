# Goes through a whole life of goadr on a Windows that has nothing of it yet.
$ErrorActionPreference = 'Stop'
function Check([bool]$ok, [string]$what) { if ($ok) { "ok: $what" } else { throw "not ok: $what" } }
$installer = Join-Path $PSScriptRoot 'install.ps1'
$bin = "$env:LOCALAPPDATA\goadr\bin"
$menu = Join-Path ([Environment]::GetFolderPath('Programs')) 'goadr.lnk'
$apps = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\goadr'
function UserPath { [Environment]::GetEnvironmentVariable('Path', 'User') }
$before = UserPath

"PowerShell $($PSVersionTable.PSVersion)"
& $installer -DryRun
Check (-not (Test-Path $bin)) 'a dry run changes nothing'
# As people do it: the text of the file, not the file.
$text = [IO.File]::ReadAllText($installer)
& ([scriptblock]::Create($text)) -Yes
Check (Test-Path $menu) 'it is in the Start menu'
Check (Test-Path $apps) 'it is under Installed apps'
Check ((UserPath) -like "*$bin*") 'it is on the PATH'
goadr version
Start-Process goadr -ArgumentList 'new', 'cmd.exe' -WindowStyle Hidden
Start-Sleep 4
goadr list
$session = Get-Process goadr-holder
& ([scriptblock]::Create($text)) -Yes
Start-Sleep 2
Check ((Get-Process goadr-holder).Id -eq $session.Id) 'a session outlives an update'
Check (@(goadr list).Count -eq 1) 'and is still listed'

Start-Process goadr
Start-Sleep 12
Check ([bool](Get-Process goadr-app -ErrorAction SilentlyContinue)) 'the window runs'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$screen = [Windows.Forms.Screen]::PrimaryScreen.Bounds
$picture = New-Object Drawing.Bitmap $screen.Width, $screen.Height
[Drawing.Graphics]::FromImage($picture).CopyFromScreen(0, 0, 0, 0, $picture.Size)
[void][IO.Directory]::CreateDirectory("$PSScriptRoot\out")
$picture.Save("$PSScriptRoot\out\window-$($PSVersionTable.PSVersion.Major).png")

# The way Settings does it.
$run = (Get-ItemProperty $apps).QuietUninstallString
cmd /c $run
Check (-not (Test-Path $bin)) 'the programs are gone'
Check (-not (Test-Path $menu)) 'the Start menu entry is gone'
Check (-not (Test-Path $apps)) 'the entry under Installed apps is gone'
Check ((UserPath) -eq $before) 'the PATH is as before'
Check (-not (Get-Process goadr* -ErrorAction SilentlyContinue)) 'nothing runs any more'
Check (Test-Path "$env:LOCALAPPDATA\goadr\core") 'the data is kept'
& $installer -Yes -NoDesktop -InstallDir "$env:LOCALAPPDATA\..\elsewhere" 2>&1 | Out-Null
Check (-not (Test-Path "$env:LOCALAPPDATA\..\elsewhere\bin")) 'data at the default location is never hidden by a link'
Remove-Item "$env:LOCALAPPDATA\goadr" -Recurse -Force
& $installer -Yes -NoDesktop -InstallDir "$env:USERPROFILE\my tools\goadr"
& "$env:USERPROFILE\my tools\goadr\bin\goadr.exe" list
Check (Test-Path "$env:USERPROFILE\my tools\goadr\core\goadr.db") 'another location holds everything'
& $installer -Uninstall -DeleteData -Yes
Check (-not (Test-Path "$env:LOCALAPPDATA\goadr")) 'nothing is left'
Check (-not (Test-Path "$env:USERPROFILE\my tools\goadr")) 'nothing is left at the other location'
'all of it works'
