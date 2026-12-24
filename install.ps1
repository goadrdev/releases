# The installer of goadr for Windows.
#
#   irm https://goadrdev.github.io/install.ps1 | iex                                    interactive
#   & ([scriptblock]::Create((irm https://goadrdev.github.io/install.ps1))) -Yes        non-interactive
#
# It installs for the current user only and needs no administrator rights.
param(
    [Alias('y')][switch]$Yes,
    [string]$InstallDir = $env:GOADR_INSTALL_DIR,
    [string]$Version = $env:GOADR_VERSION,
    [switch]$NoDesktop,
    [switch]$NoStartMenu,
    [switch]$NoModifyPath,
    [switch]$DryRun,
    [switch]$List,
    [switch]$Uninstall,
    [switch]$DeleteData,
    [switch]$Help
)

# In a scope of its own, so that nothing of it stays in the terminal it was pasted into.
$goadrFailed = & {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$site = 'https://goadrdev.github.io'
if (-not $Version) { $Version = 'v0.1.0-alpha.2' }
$from = "https://github.com/goadrdev/releases/releases/download/$Version"
if ($env:GOADR_FROM) { $from = $env:GOADR_FROM }
$toolsFile = 'goadr-windows-x86_64.zip'
$desktopFile = 'goadr-desktop-windows-x86_64.zip'
$programs = 'goadr.exe', 'goadr-core.exe', 'goadr-holder.exe'
$uninstallKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\goadr'

# Where goadr looks for its things. Another location is reached through a link from here.
$root = Join-Path $env:LOCALAPPDATA 'goadr'
$shortcut = Join-Path ([Environment]::GetFolderPath('Programs')) 'goadr.lnk'

$art = @'
...fffffffffffffffffffe...
..ffffffffffffgijkkkjihf..
.fffffffffffilmnlmlllmmki.
fffffffffehmonmprkkklllmmm
ffffffffejoonnmmuxtpmlmmnn
fffffffejponnnnmlqwxwnmnno
ffffffeionoponnnnkkvxrhono
ffffkegnoolgdbcehlqwxrcoop
ffefrfhkjfaabntuuwxxwfcppq
eefersjhdabaoxxxwusndakppq
eefeiuvoabaanxoedbaaemppqr
eeeedlrdaabaakiaaabejmprqr
eeeeekjablgaaaabaaaaabelst
eeeeeicaijaaabaaaaaaabaagr
eeeeebabbaaaaaaaaaaaaabbad
eeeebaaaaaaaaabaaaaaaaabbb
eeebaaaaaaaaabaaaaaaaaabbb
eeedaaaaaaaaaaaaaaaaaaaabb
eeeebaabdddaaaaaaaaaaaaabb
eeeeeddeedfhaaaabaaaaaaabb
ddeddeedddekdabbaaaaaaaabb
ddddddddedfkfacaaaaaaaabbb
ddddddddddhkgbbaaaaaaaaabb
.ddddddddfjjdbaaaaaaaaaaa.
..ddddddfjkeabaaaaaaaaaa..
...ddddhkkibbaaaaaaaaaa...
'@

# ---- What it looks like

# Written as numbers: older versions of PowerShell read this file without its encoding.
$rail = [string][char]0x2502; $last = [string][char]0x2514
$now = [string][char]0x25C6; $done = [string][char]0x25C7
$tick = [string][char]0x2713; $note = [string][char]0x25B2
$picked = [string][char]0x25CF; $other = [string][char]0x25CB
$on = [string][char]0x25FC; $empty = [string][char]0x25FB
$full = [string][char]0x2501; $rest = [string][char]0x2500
$dot = [string][char]0x00B7; $upDown = [string][char]0x2191 + [char]0x2193
$e = [string][char]27

$asks = $false
$looks = $false
try {
    $looks = -not [Console]::IsOutputRedirected
    $asks = $looks -and -not [Console]::IsInputRedirected -and [Environment]::UserInteractive -and -not $Yes
} catch { }
if ($looks) {
    # Consoles from before Windows 10 can't show colours this way.
    if ([Environment]::OSVersion.Version.Major -lt 10) { $looks = $false; $asks = $false }
}

$bold = ''; $dim = ''; $green = ''; $yellow = ''; $red = ''; $bright = ''; $off = ''; $clear = ''
if ($looks) {
    $off = "$e[0m"; $bold = "$e[1m"; $clear = "$e[K"
    if ($env:NO_COLOR) { $dim = "$e[2m"; $bright = "$e[1m" }
    else { $dim = "$e[90m"; $bright = "$e[1;97m"; $green = "$e[32m"; $yellow = "$e[33m"; $red = "$e[31m" }
}

function Say([string]$text) { Write-Host $text }
function Line([string]$text) { Say "$dim$rail$off  $text" }
function Gap { Say "$dim$rail$off" }
function End([string]$text) { Say "$dim$last$off  $text"; Say '' }
function Head([string]$sign, [string]$color, [string]$text) { Say "$color$sign$off  $bold$text$off" }
function Good([string]$text) { Line "$green$tick$off $text" }
function Careful([string]$text) { Line "$yellow$note$off $text" }
function Row([string]$name, [string]$value, [string]$more) {
    $text = $dim + $name.PadRight(20) + $off + $value
    if ($more) { $text += "  $dim$more$off" }
    Line $text
}
function FileRow([string]$path, [string]$what) { Line ((Short $path).PadRight(42) + "  $dim$what$off") }
function Megabytes([long]$bytes) {
    [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.0} MB', $bytes / 1000000)
}
# The way Windows itself writes it, which people can paste into Explorer.
function Short([string]$path) {
    if ($path.StartsWith($env:LOCALAPPDATA + '\', 'OrdinalIgnoreCase')) {
        return '%LOCALAPPDATA%' + $path.Substring($env:LOCALAPPDATA.Length)
    }
    if ($path.StartsWith($env:USERPROFILE + '\', 'OrdinalIgnoreCase')) {
        return '%USERPROFILE%' + $path.Substring($env:USERPROFILE.Length)
    }
    $path
}

# What ends the installer early. The text is shown where it is caught.
function Fail([string]$text) { throw [InvalidOperationException]::new("goadr:$text") }
function Cancel { throw [OperationCanceledException]::new('goadr') }

function Banner {
    Say ''
    $wide = $false
    try { $wide = $looks -and [Console]::WindowWidth -ge 76 -and [Console]::WindowHeight -ge 34 } catch { }
    if (-not $wide -or $env:NO_COLOR) {
        Say "  ${bright}goadr$off  $dim$Version$off"
        Say '  Take your agents by the horns.'
        Say ''
        return
    }
    # Two rows of the icon in each line, as the upper and the lower half of a sign.
    $upper = [string][char]0x2580; $lower = [string][char]0x2584
    $rows = $art -split "`r?`n" | Where-Object { $_ }
    $all = New-Object Text.StringBuilder
    for ($y = 0; $y -lt $rows.Count; $y += 2) {
        [void]$all.Append('  ')
        for ($x = 0; $x -lt $rows[$y].Length; $x++) {
            $a = $rows[$y][$x]; $b = [char]'.'
            if ($y + 1 -lt $rows.Count) { $b = $rows[$y + 1][$x] }
            $first = [int]$a - 97 + 232; $second = [int]$b - 97 + 232
            if ($a -eq '.' -and $b -eq '.') { [void]$all.Append("$e[0m ") }
            elseif ($b -eq '.') { [void]$all.Append("$e[0;38;5;${first}m$upper") }
            elseif ($a -eq '.') { [void]$all.Append("$e[0;38;5;${second}m$lower") }
            else { [void]$all.Append("$e[38;5;$first;48;5;${second}m$upper") }
        }
        [void]$all.Append("$e[0m")
        if ($y -eq 10) { [void]$all.Append("    ${bright}goadr$off  $dim$Version$off") }
        if ($y -eq 12) { [void]$all.Append('    Take your agents by the horns.') }
        [void]$all.Append("`n")
    }
    Say $all.ToString()
}

# ---- Asking

# Goes back over what was drawn, however far the window has scrolled meanwhile.
function Back([int]$lines) { if ($lines -gt 0) { [Console]::Write("$e[${lines}A`r$e[J") } }

function Item([string]$name, [string]$shown, [string]$more) {
    [pscustomobject]@{ Name = $name; Shown = $shown; More = $more }
}

# The names that were chosen; one, or with -Many any number.
function Choose([string]$title, $items, $answer, [switch]$Many) {
    $items = @($items); $answer = @($answer); $at = 0; $drawn = 0
    $width = ($items | ForEach-Object { $_.Shown.Length } | Measure-Object -Maximum).Maximum
    if (-not $Many) { for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i].Name -eq $answer[0]) { $at = $i } } }
    [Console]::Write("$e[?25l$e[?7l")
    try {
        while ($true) {
            $text = New-Object Text.StringBuilder
            if ($drawn) { [void]$text.Append("$e[${drawn}A`r") }
            [void]$text.Append("$bright$now$off  $bold$title$off$clear`n")
            for ($i = 0; $i -lt $items.Count; $i++) {
                $item = $items[$i]
                if ($Many) { if ($answer -contains $item.Name) { $sign = "$green$on$off" } else { $sign = "$dim$empty$off" } }
                elseif ($i -eq $at) { $sign = "$green$picked$off" } else { $sign = "$dim$other$off" }
                if ($i -eq $at) { $look = $bright; $moreLook = $off } else { $look = $off; $moreLook = $dim }
                [void]$text.Append("$dim$rail$off  $sign $look$($item.Shown.PadRight($width))$off  $moreLook$($item.More)$off$clear`n")
            }
            if ($Many) { $foot = "$upDown move $dot space select $dot enter confirm $dot q quit" }
            else { $foot = "$upDown move $dot enter select $dot q quit" }
            [void]$text.Append("$dim$last$off  $dim$foot$off$clear`n")
            [Console]::Write($text.ToString())
            $drawn = $items.Count + 2
            $key = [Console]::ReadKey($true)
            $letter = [string]$key.KeyChar
            if ($key.Key -eq 'UpArrow' -or $letter -eq 'k') { $at = ($at + $items.Count - 1) % $items.Count }
            elseif ($key.Key -eq 'DownArrow' -or $letter -eq 'j') { $at = ($at + 1) % $items.Count }
            elseif ($letter -match '^[1-9]$') { if ([int]$letter -le $items.Count) { $at = [int]$letter - 1 } }
            elseif ($key.Key -eq 'Spacebar') {
                if ($Many) {
                    $name = $items[$at].Name
                    if ($answer -contains $name) { $answer = @($answer | Where-Object { $_ -ne $name }) } else { $answer += $name }
                }
            }
            elseif ($key.Key -eq 'Enter') { if (-not $Many) { $answer = @($items[$at].Name) }; break }
            elseif ($key.Key -eq 'Escape' -or $letter -eq 'q') {
                Back $drawn
                Head $done $dim $title
                Cancel
            }
        }
    } finally { [Console]::Write("$e[?25h$e[?7h") }
    Back $drawn
    Head $done $dim $title
    $chosen = ($items | Where-Object { $answer -contains $_.Name } | ForEach-Object { $_.Shown }) -join ', '
    if (-not $chosen) { $chosen = 'None' }
    Line "$dim$chosen$off"
    Gap
    $answer
}

function Ask-Folder([string]$title, [string]$folder) {
    while ($true) {
        Head $now $bright $title
        Line "${dim}Type a path, or press Enter for $off$(Short $folder)"
        [Console]::Write("$dim$last$off  ")
        $typed = [Console]::ReadLine()
        Back 3
        if (-not $typed) { $typed = $folder }
        $typed = [Environment]::ExpandEnvironmentVariables($typed.Trim().Trim('"'))
        if ($typed -match '^~([\\/]|$)') { $typed = $env:USERPROFILE + $typed.Substring(1) }
        $typed = $typed.Replace('/', '\')
        if ($typed.Length -gt 3) { $typed = $typed.TrimEnd('\') }
        $why = Wrong-Home $typed
        if (-not $why) { break }
        Careful "${typed}: $why"
    }
    Head $done $dim $title
    Line "$dim$(Short $typed)$off"
    Gap
    $typed
}

# Says what is wrong with a folder, or nothing.
function Wrong-Home([string]$path) {
    if ($path -notmatch '^[A-Za-z]:\\[^:*?"<>|;%]*$') { return 'enter a full path on a local drive, such as D:\Apps\goadr' }
    if ($path -eq $root) { return }
    if ($path.StartsWith("$root\", 'OrdinalIgnoreCase')) { return 'this is inside the default location' }
    if ($path.Length -gt 100) { return 'the path is too long (maximum 100 characters)' }
    if (Test-Path -LiteralPath $path -PathType Leaf) { return 'this is a file, not a folder' }
    if ((Test-Path -LiteralPath $path) -and (Get-ChildItem -LiteralPath $path -Force | Select-Object -First 1)) {
        return "the folder is not empty. Try $(Join-Path $path 'goadr')"
    }
    if (-not (Test-Path -LiteralPath $path.Substring(0, 3))) { return 'there is no such drive' }
}

# ---- This computer

function Target-Of([string]$path) { # where a link leads, or nothing
    $item = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return [string](@($item.Target)[0]) }
}

function Read-Record([string]$folder) {
    $file = Join-Path $folder 'install'
    $record = @{}
    if (Test-Path -LiteralPath $file -PathType Leaf) {
        foreach ($text in [IO.File]::ReadAllLines($file)) {
            $name, $value = $text -split ' ', 2
            if ($value) { $record[$name] = $value }
        }
    }
    $record
}

function User-Path {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
    if (-not $key) { return '' }
    try { [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames') } finally { $key.Dispose() }
}

function Set-UserPath([string]$path) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
    try {
        # Entries such as %USERPROFILE%\bin have to stay as they are.
        $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString
        if ($key.GetValueNames() -contains 'Path') { $kind = $key.GetValueKind('Path') }
        $key.SetValue('Path', $path, $kind)
    } finally { $key.Dispose() }
    # Tells every program that it changed, which the registry alone does not.
    [Environment]::SetEnvironmentVariable('GOADR_INSTALLER', $null, 'User')
}

function Same-Folder([string]$one, [string]$two) {
    [Environment]::ExpandEnvironmentVariables($one).TrimEnd('\') -eq $two.TrimEnd('\')
}
function On-Path([string]$folder) { [bool](($env:Path -split ';') | Where-Object { $_ -and (Same-Folder $_ $folder) }) }

# Everything that runs from our folder, also if its file has another name meanwhile.
function Running([string]$name) {
    $places = @((Join-Path $installDir 'bin'), (Join-Path $root 'bin'))
    Get-Process -Name $name -ErrorAction SilentlyContinue | Where-Object {
        $path = $null
        try { $path = $_.Path } catch { }
        $path -and ($places -contains (Split-Path $path))
    }
}

function Get-File([string]$name, [string]$to, [long]$size, [string]$what) {
    foreach ($pause in 1, 3, 0) {
        try { Get-Once $name $to $size $what; return } catch {
            if ($pause -eq 0) { if ($looks) { [Console]::Write("`r$clear$e[?25h") }; throw }
            Start-Sleep $pause
        }
    }
}

function Get-Once([string]$name, [string]$to, [long]$size, [string]$what) {
    $request = [Net.WebRequest]::Create("$from/$name")
    $request.Timeout = 20000
    $response = $request.GetResponse()
    $in = $response.GetResponseStream()
    $out = [IO.File]::Create($to)
    try {
        $buffer = New-Object byte[] 262144
        $have = 0L; $shown = [Diagnostics.Stopwatch]::StartNew(); $next = 0
        while (($count = $in.Read($buffer, 0, $buffer.Length)) -gt 0) {
            $out.Write($buffer, 0, $count); $have += $count
            if ($looks -and $what -and $size -and $shown.ElapsedMilliseconds -ge $next) {
                $next = $shown.ElapsedMilliseconds + 80
                $filled = [int][Math]::Min(28, [Math]::Floor($have * 28 / $size))
                [Console]::Write("`r$e[?25l$dim$rail$off  Downloading $what  $green$($full * $filled)$off$dim$($rest * (28 - $filled))$off  $dim$(Megabytes $have) / $(Megabytes $size)$off$clear")
            }
        }
    } finally { $out.Dispose(); $in.Dispose(); $response.Dispose() }
    if ($looks -and $what) { [Console]::Write("`r$clear$e[?25h") }
}

function Fetch([string]$name, [string]$what) {
    $file = Join-Path $work $name
    try { Get-File $name $file $sizes[$name] $what } catch { Fail "Download failed: $name. $($_.Exception.GetBaseException().Message)" }
    if (-not $sums[$name]) { Fail "$name is not part of goadr $Version." }
    $bytes = [IO.File]::OpenRead($file)
    # Not Get-FileHash, which is missing when one PowerShell starts another version of it.
    try { $hash = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash($bytes)) } finally { $bytes.Dispose() }
    if ($hash.Replace('-', '') -ne $sums[$name]) {
        Fail "Checksum mismatch: $name. The download is incomplete or was altered."
    }
    Good "Downloaded $what  $dim$(Megabytes (Get-Item -LiteralPath $file).Length), checksum verified$off"
    [IO.Compression.ZipFile]::ExtractToDirectory($file, $work)
}

# ---- What will be done

function Has([string]$name) { $script:extras -contains $name }
function Yes-No([bool]$value) { if ($value) { 'Yes' } else { 'No' } }
function Components { if (Has 'app') { 'Desktop app, command-line tool' } else { 'Command-line tool' } }

function Show-Summary {
    $before = ''
    if ($installed -and $was -ne $Version) { $before = "installed: $was" }
    Row 'System' $system
    Row 'Version' $Version $before
    Row 'Components' (Components) $noApp
    Row 'Install location' (Short $installDir)
    if (Has 'app') { Row 'Start menu' (Yes-No (Has 'menu')) }
    if (Has 'path') { Row 'Modify PATH' 'Yes' 'for your user only' }
    elseif (On-Path $bin) { Row 'Modify PATH' 'No' 'already on your PATH' }
    else { Row 'Modify PATH' 'No' }
    $total = $sizes[$toolsFile]
    if (Has 'app') { $total += $sizes[$desktopFile] }
    Row 'Download size' (Megabytes $total)
}

function Show-Files {
    FileRow (Join-Path $installDir 'bin') 'Programs'
    FileRow (Join-Path $installDir 'core') 'Sessions, history and settings'
    FileRow (Join-Path $installDir 'install') 'Installation record'
    if ((Has 'app') -and (Has 'menu')) { FileRow $shortcut 'Start menu shortcut' }
    if ($installDir -ne $root) { FileRow $root 'Link to the install location' }
    if (Has 'path') { Line ('PATH of your user'.PadRight(42) + "  ${dim}One entry added$off") }
    Line ('Installed apps in Settings'.PadRight(42) + "  ${dim}Entry to uninstall goadr$off")
}

function Customize {
    if (-not $installed) {
        $script:installDir = Ask-Folder 'Install location' $installDir
        $script:bin = Join-Path $installDir 'bin'
    }
    $rest = @($script:extras | Where-Object { $_ -ne 'app' })
    $kept = Has 'app'
    if (-not $noApp) {
        $answer = 'tools'
        if ($kept) { $answer = 'app' }
        $kept = (Choose 'Components' @(
                (Item 'app' 'Desktop app and command-line tool' (Megabytes ($sizes[$toolsFile] + $sizes[$desktopFile])))
                (Item 'tools' 'Command-line tool only' (Megabytes $sizes[$toolsFile]))
            ) $answer) -eq 'app'
        if ($kept -and -not (Has 'app')) { $rest += 'menu' }
    }
    $items = @()
    if ($kept) { $items += Item 'menu' 'Add to Start menu' '' } else { $rest = @($rest | Where-Object { $_ -ne 'menu' }) }
    if ((Has 'path') -or -not (On-Path $bin)) { $items += Item 'path' 'Add goadr to PATH' 'for your user only' }
    if ($items) { $rest = @(Choose 'Additional options' $items $rest -Many) }
    $script:extras = @($rest | Where-Object { $_ })
    if ($kept) { $script:extras += 'app' }
}

function Ask-Everything {
    if ($installed) {
        Head $done $dim "goadr $was is installed in $(Short $installDir)"
        Gap
        $update = "Update to $Version"
        if ($was -eq $Version) { $update = "Reinstall $Version" }
        $does = Choose 'What would you like to do?' @(
            (Item 'install' $update 'Your sessions, history and settings are kept')
            (Item 'change' 'Modify installation' 'Components, Start menu, PATH')
            (Item 'list' 'Show installed files' '')
            (Item 'remove' 'Uninstall' '')
            (Item 'cancel' 'Cancel' '')
        ) 'install'
        if ($does -eq 'cancel') { Cancel }
        if ($does -ne 'change') { return $does }
        Customize
    }
    while ($true) {
        Head $now $bright 'Installation summary'
        Show-Summary
        Gap
        $answer = Choose 'Proceed with installation?' @(
            (Item 'go' 'Proceed' '')
            (Item 'custom' 'Customize' 'Location, components, Start menu, PATH')
            (Item 'files' 'Show files and folders' 'Everything that will be created or changed')
            (Item 'cancel' 'Cancel' '')
        ) 'go'
        if ($answer -eq 'go') { return 'install' }
        if ($answer -eq 'cancel') { Cancel }
        if ($answer -eq 'custom') { Customize; continue }
        Head $now $bright 'Files and folders'
        Show-Files
        Gap
        Line "${dim}Installed for $env:USERNAME only. Administrator rights are not required.$off"
        Line "${dim}Source: $($from -replace '^https://', '')$off"
        Gap
    }
}

# ---- Doing it

# A program that runs can't be replaced, but it can get another name.
function Put([string]$source, [string]$goal) {
    if (Test-Path -LiteralPath $goal) {
        try { Remove-Item -LiteralPath $goal -Force } catch {
            $number = 1
            while (Test-Path -LiteralPath "$goal.$number.old") { $number++ }
            Move-Item -LiteralPath $goal -Destination "$goal.$number.old"
        }
    }
    Move-Item -LiteralPath $source -Destination $goal
}

function Remove-Old {
    Get-ChildItem -LiteralPath $bin -Filter '*.old' -ErrorAction SilentlyContinue |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue }
}

function Install-All {
    Head $now $bright "Installing goadr $Version"
    # Everything is here and whole before anything is changed.
    Fetch $toolsFile 'goadr'
    if (Has 'app') { Fetch $desktopFile 'desktop app' }
    $tools = Join-Path $work 'goadr'; $desktop = Join-Path $work 'goadr-desktop'
    foreach ($name in $programs) {
        if (-not (Test-Path -LiteralPath (Join-Path $tools $name))) { Fail "The package is incomplete: $name is missing." }
    }
    if ((Has 'app') -and -not (Test-Path -LiteralPath (Join-Path $desktop 'goadr-app.exe'))) {
        Fail 'The package is incomplete: goadr-app.exe is missing.'
    }

    $script:changed = $true
    [void][IO.Directory]::CreateDirectory($installDir)
    if ($installDir -ne $root -and -not (Target-Of $root)) {
        # An empty folder may be there already; anything else was refused before.
        if (Test-Path -LiteralPath $root) { [IO.Directory]::Delete($root) }
        [void](New-Item -ItemType Junction -Path $root -Target $installDir)
    }
    [void][IO.Directory]::CreateDirectory($bin)
    Remove-Old
    foreach ($file in Get-ChildItem -LiteralPath $tools -File) { Put $file.FullName (Join-Path $bin $file.Name) }
    $app = Join-Path $bin 'goadr-app.exe'
    if (Has 'app') { Put (Join-Path $desktop 'goadr-app.exe') $app }
    elseif (Test-Path -LiteralPath $app) { Stop-Ours 'goadr-app'; Remove-Item -LiteralPath $app -Force }
    if ((Has 'app') -and (Has 'menu')) {
        $link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
        $link.TargetPath = $app; $link.WorkingDirectory = $env:USERPROFILE
        $link.Description = 'Terminals and coding agents on your machines'
        $link.Save()
        Good 'Added goadr to the Start menu'
    } else { Remove-Shortcut }
    Good "Installed to $(Short $installDir)"

    if (Has 'path') {
        $all = User-Path
        if (-not (($all -split ';') | Where-Object { $_ -and (Same-Folder $_ $bin) })) {
            # A PATH may end with a semicolon, and removing ours has to leave it as it was.
            if ($all -eq '') { Set-UserPath $bin }
            elseif ($all.EndsWith(';')) { Set-UserPath "$all$bin;" }
            else { Set-UserPath "$all;$bin" }
        }
        Good 'Added goadr to PATH'
        # Also in this terminal, so that it works at once.
        if (-not (On-Path $bin)) { $env:Path = "$($env:Path.TrimEnd(';'));$bin" }
    } elseif ($record['extras'] -match '\bpath\b') { Remove-FromPath }

    $text = "version $Version`nextras $($script:extras -join ' ')`n"
    [IO.File]::WriteAllText((Join-Path $installDir 'install'), $text)
    Register-App

    if (Running 'goadr-core*') {
        Start-Process -FilePath (Join-Path $bin 'goadr-core.exe') -ArgumentList '--take-over', "`"$(Join-Path $root 'core')`"" -WindowStyle Hidden
        Good 'Restarted the background service. Running sessions were not interrupted'
        if (Running 'goadr-app*') { Line 'Close and reopen the goadr window to finish the update.' }
    }
    $script:changed = $false
    Gap
    if ($installed) { Head $done $green "goadr $Version is ready" } else { Head $done $green 'goadr was installed successfully' }
    Gap
    if (On-Path $bin) { Line 'To get started, run:'; Gap; Line "  ${bold}goadr$off" }
    else { Line 'To get started, run:'; Gap; Line "  ${bold}& `"$(Join-Path $bin 'goadr.exe')`"$off" }
    if ((Has 'app') -and (Has 'menu')) { Gap; Line 'You can also open goadr from the Start menu.' }
    Gap
    Line "${dim}Update:        run this installer again$off"
    Line "${dim}Uninstall:     Settings, Apps, Installed apps$off"
    End "${dim}Learn more:    $site$off"
}

function Register-App {
    if ($env:GOADR_FROM -and $NoStartMenu) { return }
    $script = Join-Path $bin 'install.ps1'
    if (-not (Test-Path -LiteralPath $script)) { return }
    if (-not (Test-Path $uninstallKey)) { [void](New-Item $uninstallKey -Force) }
    $run = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$script`" -Uninstall"
    $size = [int]((Get-ChildItem -LiteralPath $bin -File | Measure-Object Length -Sum).Sum / 1024)
    $values = @{
        DisplayName = 'goadr'; DisplayVersion = $Version.TrimStart('v'); Publisher = 'goadr'
        DisplayIcon = (Join-Path $bin $(if (Has 'app') { 'goadr-app.exe' } else { 'goadr.exe' }))
        InstallLocation = $installDir; URLInfoAbout = $site
        UninstallString = $run; QuietUninstallString = "$run -Yes"
    }
    foreach ($name in $values.Keys) { Set-ItemProperty $uninstallKey $name $values[$name] }
    foreach ($name in 'NoModify', 'NoRepair') { Set-ItemProperty $uninstallKey $name 1 -Type DWord }
    Set-ItemProperty $uninstallKey EstimatedSize $size -Type DWord
}

function Remove-Shortcut {
    if (-not (Test-Path -LiteralPath $shortcut)) { return }
    $goal = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut).TargetPath
    if ($goal -eq (Join-Path $bin 'goadr-app.exe')) { Remove-Item -LiteralPath $shortcut -Force }
}

function Remove-FromPath {
    $all = User-Path
    $kept = @($all -split ';' | Where-Object { -not ($_ -and (Same-Folder $_ $bin)) }) -join ';'
    if ($kept -ne $all) { Set-UserPath $kept }
    $env:Path = @($env:Path -split ';' | Where-Object { -not ($_ -and (Same-Folder $_ $bin)) }) -join ';'
}

function Stop-Ours([string]$name) {
    foreach ($process in @(Running $name)) {
        try { $process.Kill(); [void]$process.WaitForExit(5000) } catch { }
    }
}

function Uninstall-All {
    if (-not $installed) { Fail 'goadr is not installed.' }
    $everything = [bool]$DeleteData
    # Windows lets nobody remove a program that runs.
    $sessions = @(Running 'goadr-holder*').Count
    if ($asks) {
        if ($sessions) { Careful "$sessions running session(s) will be stopped"; Gap }
        $answer = Choose "Uninstall goadr ${was}?" @(
            (Item 'keep' 'Uninstall, keep my data' "History and settings stay in $(Short $installDir)")
            (Item 'all' 'Uninstall and delete all data' '')
            (Item 'cancel' 'Cancel' '')
        ) 'keep'
        if ($answer -eq 'cancel') { Cancel }
        if ($answer -eq 'all') {
            $sure = Choose 'This permanently deletes your sessions, history and settings. Continue?' @((Item 'no' 'No' ''), (Item 'yes' 'Yes, delete everything' '')) 'no'
            if ($sure -ne 'yes') { Cancel }
            $everything = $true
        }
    }
    $script:changed = $true
    # The core first, or it would start new ones.
    foreach ($name in 'goadr-app*', 'goadr-core*', 'goadr-holder*', 'OpenConsole*', 'goadr') { Stop-Ours $name }
    Remove-Shortcut
    if ($record['extras'] -match '\bpath\b') { Remove-FromPath }
    if (Test-Path $uninstallKey) { Remove-Item $uninstallKey -Recurse -Force }
    Remove-Old
    foreach ($name in $programs + @('goadr-app.exe', 'conpty.dll', 'OpenConsole.exe', 'install.ps1', 'LICENSE.txt', 'THIRD_PARTY.txt')) {
        $file = Join-Path $bin $name
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
    }
    Remove-Empty $bin
    Remove-Item -LiteralPath (Join-Path $installDir 'install') -Force -ErrorAction SilentlyContinue
    if ($everything) {
        $core = Join-Path $installDir 'core'
        if (Test-Path -LiteralPath $core) { Remove-Item -LiteralPath $core -Recurse -Force }
        if ($installDir -ne $root) { if (Target-Of $root) { [IO.Directory]::Delete($root) } }
        Remove-Empty $installDir
    }
    $script:changed = $false
    Head $done $green 'goadr was uninstalled'
    if ($everything) { End 'All data was deleted.' }
    else { End "Your data is still in $(Short $installDir). Installing goadr again picks it up." }
}

function Remove-Empty([string]$folder) {
    if ((Test-Path -LiteralPath $folder) -and -not (Get-ChildItem -LiteralPath $folder -Force)) { [IO.Directory]::Delete($folder) }
}

function Usage {
    Say "goadr installer $Version

Usage:
  irm $site/install.ps1 | iex                                  interactive
  & ([scriptblock]::Create((irm $site/install.ps1))) -Yes      non-interactive

Options:
  -Yes                 Run without prompts, using defaults and the options below
  -InstallDir DIR      Install location        [default: %LOCALAPPDATA%\goadr]
  -Version VERSION     Install a specific version  [default: $Version]
  -NoDesktop           Command-line tool only, without the desktop app
  -NoStartMenu         Do not add goadr to the Start menu
  -NoModifyPath        Do not change your PATH
  -DryRun              Show what would be installed, then exit
  -List                List all installed files and folders
  -Uninstall           Remove goadr and stop its sessions; your data is kept
  -DeleteData          With -Uninstall: also delete sessions, history and settings
  -Help                Show this help

Environment variables:
  GOADR_INSTALL_DIR, GOADR_VERSION"
}

# ---- Start

$work = $null
$script:changed = $false
$script:extras = @()
$encoding = $null
try {
    if ($Help) { Usage; return }
    if ($env:OS -ne 'Windows_NT') { Fail "This installer is for Windows. For other systems, see $site/install/" }
    if ($PSVersionTable.PSVersion.Major -lt 5) { Fail 'PowerShell 5 or newer is required.' }
    try { $encoding = [Console]::OutputEncoding; [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    $machine = $env:PROCESSOR_ARCHITEW6432
    if (-not $machine) { $machine = $env:PROCESSOR_ARCHITECTURE }
    $build = [Environment]::OSVersion.Version.Build
    if ($build -lt 17763) { Fail 'goadr requires Windows 10 version 1809 or newer.' }
    if ($machine -eq 'ARM64') {
        if ($build -lt 22000) { Fail 'On ARM, goadr requires Windows 11.' }
    } elseif ($machine -ne 'AMD64') { Fail "Unsupported architecture: $machine. goadr runs on 64-bit Windows." }
    $system = "Windows $(if ($build -ge 22000) { '11' } else { '10' }), $(if ($machine -eq 'ARM64') { 'arm64' } else { 'x86_64' })"

    # What is there already
    $linked = Target-Of $root
    $home_ = $root
    if ($linked) { $home_ = $linked }
    $record = Read-Record $home_
    $installed = [bool]$record['version'] -and (Test-Path -LiteralPath (Join-Path $home_ 'bin\goadr.exe'))
    $was = $record['version']
    if ($InstallDir) {
        $InstallDir = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($InstallDir)).TrimEnd('\')
        if ($installed -and $InstallDir -ne $home_) { Fail "goadr is already installed in $home_. Uninstall it first to use another location." }
        if (-not $installed -and $InstallDir -ne $home_) { $why = Wrong-Home $InstallDir; if ($why) { Fail "${InstallDir}: $why" } }
    } else { $InstallDir = $home_ }
    $script:installDir = $InstallDir
    $script:bin = Join-Path $InstallDir 'bin'

    if ($List) {
        if (-not $installed) { Fail 'goadr is not installed.' }
        $script:extras = @($record['extras'] -split ' ' | Where-Object { $_ })
        Say "$dim$([char]0x250C)$off  goadr $was"
        Show-Files
        End "Total size: $(Megabytes ((Get-ChildItem -LiteralPath $installDir -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum))"
        return
    }
    if ($Uninstall) { Uninstall-All; return }

    Banner
    $work = Join-Path ([IO.Path]::GetTempPath()) "goadr-$([Guid]::NewGuid().ToString('N'))"
    [void][IO.Directory]::CreateDirectory($work)
    $list = Join-Path $work 'SHA256SUMS'
    try { Get-File 'SHA256SUMS' $list 0 '' } catch { Fail "Could not download goadr $Version. $($_.Exception.GetBaseException().Message)" }
    $sums = @{}; $sizes = @{}
    foreach ($text in [IO.File]::ReadAllLines($list)) {
        if ($text -match '^# (\d+) (\S+)$') { $sizes[$Matches[2]] = [long]$Matches[1] }
        elseif ($text -match '^([0-9a-f]{64}) [ *](\S+)$') { $sums[$Matches[2]] = $Matches[1] }
    }
    if (-not $sums[$toolsFile]) { Fail "goadr $Version is not available for Windows." }
    $noApp = ''
    if (-not $sums[$desktopFile]) { $noApp = 'desktop app is not available yet' }

    if ($installed) { $script:extras = @($record['extras'] -split ' ' | Where-Object { $_ }) }
    else {
        if (-not $noApp) { $script:extras += 'app', 'menu' }
        if (-not (On-Path $bin)) { $script:extras += 'path' }
    }
    if ($NoDesktop -or $noApp) { $script:extras = @($script:extras | Where-Object { $_ -ne 'app' -and $_ -ne 'menu' }) }
    if ($NoStartMenu) { $script:extras = @($script:extras | Where-Object { $_ -ne 'menu' }) }
    if ($NoModifyPath) { $script:extras = @($script:extras | Where-Object { $_ -ne 'path' }) }

    if ($DryRun) {
        Head $now $bright 'Installation summary'
        Show-Summary
        Gap
        Line "${bold}Files and folders$off"
        Show-Files
        End 'Dry run. No changes were made.'
        return
    }
    $does = 'install'
    if ($asks) { $does = Ask-Everything }
    # The default location has to be free for a link to the chosen one.
    if ($does -eq 'install' -and $installDir -ne $root -and -not (Target-Of $root) -and (Test-Path -LiteralPath $root) -and
        (Get-ChildItem -LiteralPath $root -Force | Select-Object -First 1)) {
        Fail "$(Short $root) already contains files, so another location can't be used. Install to the default location, or move that folder away."
    }
    switch ($does) {
        'install' { Install-All }
        'list' { Show-Files; End "Installed for $env:USERNAME only" }
        'remove' { Uninstall-All }
    }
} catch [OperationCanceledException] {
    End 'Canceled. No changes were made.'
    $true
} catch {
    $text = $_.Exception.Message
    if ($text.StartsWith('goadr:')) { $text = $text.Substring(6) } else { $text = "$text (line $($_.InvocationInfo.ScriptLineNumber))" }
    Say "${red}error:$off $text"
    if ($script:changed) { Say 'The installation did not complete. Your data was not touched. Run the installer again to finish it.' }
    else { Say 'No changes were made.' }
    $true
} finally {
    if ($work -and (Test-Path -LiteralPath $work)) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
    if ($encoding) { try { [Console]::OutputEncoding = $encoding } catch { } }
}
}
# `exit` would close a terminal that this was pasted into.
if ($goadrFailed -and $PSCommandPath) { exit 1 }
