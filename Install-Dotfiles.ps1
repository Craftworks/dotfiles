#Requires -Version 5.1
<#
.SYNOPSIS
Windows installer: choose a profile, ensure Neovim, write ~/.dotfiles-profile,
hook up PowerShell and Neovim config, and (local) vim-plug + PlugInstall.

.DESCRIPTION
Same meaning as install.sh on Unix:
  - profile names portable | local | server, asked interactively (no arguments)
  - ~/.dotfiles-profile holds exactly one line: the profile name
  - server is Linux only, so it stops here before anything is written
  - pinned versions and checksums come from install-pins.env (shared file)
Needs neither Make nor bash. Re-running is safe; finished steps are reported
as already done.

Run from the repo:
  powershell -ExecutionPolicy Bypass -File .\Install-Dotfiles.ps1

This file is ASCII only on purpose: Windows PowerShell 5.1 reads BOM-less
scripts as ANSI, so non-ASCII text could garble strings.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
# The Invoke-WebRequest progress bar makes 5.1 downloads many times slower.
$ProgressPreference = 'SilentlyContinue'

$DotfilesRoot = $PSScriptRoot
$ProfileFile = Join-Path $HOME '.dotfiles-profile'
$ProfileMarker = '# dotfiles'

function Write-Step([string]$Message) {
    Write-Host "dotfiles install: $Message"
}

function Get-Elapsed([Diagnostics.Stopwatch]$Watch) {
    return ('{0}s' -f [int]$Watch.Elapsed.TotalSeconds)
}

# Reads install-pins.env with the same rules as install.sh: only KEY='value'
# lines, nothing evaluated. Throws on any other line or a missing key.
function Read-Pins {
    $file = Join-Path $DotfilesRoot 'install-pins.env'
    if (-not (Test-Path -LiteralPath $file)) {
        throw "missing $file (pinned versions); restore it from git"
    }
    $pins = @{}
    $n = 0
    foreach ($line in [IO.File]::ReadAllLines($file)) {
        $n++
        if ($line -eq '' -or $line.StartsWith('#')) { continue }
        if ($line -cnotmatch "^([A-Za-z0-9_]+)='([^']*)'$") {
            throw "$file line $n is not KEY='value': $line"
        }
        $pins[$Matches[1]] = $Matches[2]
    }
    foreach ($key in 'NVIM_VERSION', 'NVIM_SHA256_win64', 'VIM_PLUG_COMMIT', 'VIM_PLUG_SHA256') {
        if (-not $pins.ContainsKey($key) -or $pins[$key] -eq '') {
            throw "$file has no value for $key"
        }
    }
    return $pins
}

function Read-ProfileChoice {
    while ($true) {
        Write-Host ''
        Write-Host 'Select profile:'
        Write-Host '  1) portable - borrowed machine, minimal setup'
        Write-Host '  2) local    - your daily machine'
        Write-Host '  3) server   - Linux server / SSH (Linux only)'
        $choice = Read-Host 'Enter 1, 2, or 3 (or portable | local | server)'
        $normalized = ($choice -replace '\s', '').ToLowerInvariant()
        if ($normalized -eq '1' -or $normalized -eq 'portable') { return 'portable' }
        if ($normalized -eq '2' -or $normalized -eq 'local') { return 'local' }
        if ($normalized -eq '3' -or $normalized -eq 'server') { return 'server' }
        Write-Step "invalid choice $choice - use 1-3 or portable | local | server"
    }
}

# Runs a native command with stderr merged into the captured output.
# Windows PowerShell turns native stderr into errors under 'Stop', so the
# preference is relaxed only around the call.
function Invoke-Native([string]$Exe, [string[]]$Arguments) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = @(& $Exe @Arguments 2>&1 | ForEach-Object { "$_" })
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previous
    }
    return @{ Code = $code; Output = $output }
}

function Invoke-Download([string]$Url, [string]$OutFile) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    try {
        Invoke-WebRequest -Uri $Url -OutFile $OutFile -UseBasicParsing -TimeoutSec 600
    } catch {
        $status = 'none'
        $response = $_.Exception.PSObject.Properties['Response']
        if ($response -and $response.Value) { $status = [int]$response.Value.StatusCode }
        throw "download failed (HTTP $status): $($_.Exception.Message) for $Url"
    }
}

function Get-Sha256([string]$Path) {
    return (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToLowerInvariant()
}

function New-WorkDir([string]$Parent) {
    $dir = Join-Path $Parent ('.download.' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    return $dir
}

# Adds $Dir to the user PATH in the registry, keeping REG_EXPAND_SZ entries
# such as %USERPROFILE% unexpanded, then tells Explorer so new terminals see
# it. Also adds it to this session. Returns what it did.
function Add-UserPath([string]$Dir) {
    if (($env:Path -split ';') -notcontains $Dir) { $env:Path = "$Dir;$env:Path" }

    $key = Get-Item -LiteralPath 'HKCU:\Environment'
    $raw = [string]$key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    $parts = @($raw -split ';' | Where-Object { $_ -ne '' })
    $expanded = @($parts | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_) })
    if ($expanded -contains $Dir) { return 'already on user PATH' }

    $newValue = (@($parts) + $Dir) -join ';'
    Set-ItemProperty -LiteralPath 'HKCU:\Environment' -Name 'Path' -Value $newValue -Type ExpandString

    if (-not ('Dotfiles.NativeMethods' -as [type])) {
        Add-Type -Namespace 'Dotfiles' -Name 'NativeMethods' -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError = true, CharSet = System.Runtime.InteropServices.CharSet.Auto)]
public static extern System.IntPtr SendMessageTimeout(System.IntPtr hWnd, uint Msg, System.UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out System.UIntPtr lpdwResult);
'@
    }
    $result = [UIntPtr]::Zero
    # HWND_BROADCAST, WM_SETTINGCHANGE, SMTO_ABORTIFHUNG, 5s
    [void][Dotfiles.NativeMethods]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [UIntPtr]::Zero, 'Environment', 2, 5000, [ref]$result)
    return 'added to user PATH (new terminals pick it up)'
}

# Returns the full path of a usable nvim.exe, downloading the pinned win64
# zip when none is on PATH. The install dir only appears after download,
# checksum, unpack, and a --version run all pass.
function Install-Neovim($Pins) {
    $existing = Get-Command nvim -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($existing) {
        $version = (Invoke-Native $existing.Path @('--version')).Output | Select-Object -First 1
        Write-Step "neovim - already installed: $($existing.Path) ($version)"
        return $existing.Path
    }

    $nvimVersion = $Pins['NVIM_VERSION']
    $installDir = Join-Path $HOME ".local\nvim\$nvimVersion"
    $binDir = Join-Path $installDir 'bin'
    $exe = Join-Path $binDir 'nvim.exe'

    if (Test-Path -LiteralPath $exe) {
        Write-Step "neovim - reusing earlier unpack at $installDir"
    } elseif (Test-Path -LiteralPath $installDir) {
        throw "$installDir exists but has no bin\nvim.exe; remove it and re-run"
    } else {
        $asset = 'nvim-win64.zip'
        $url = "https://github.com/neovim/neovim/releases/download/$nvimVersion/$asset"
        $parent = Split-Path -Parent $installDir
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
        $work = New-WorkDir $parent
        try {
            $watch = [Diagnostics.Stopwatch]::StartNew()
            Write-Step "neovim - downloading $url"
            $zip = Join-Path $work $asset
            Invoke-Download $url $zip

            $expected = $Pins['NVIM_SHA256_win64']
            $actual = Get-Sha256 $zip
            if ($actual -ne $expected) {
                throw "sha256 mismatch for $asset (expected $expected, got $actual)"
            }

            $unpacked = Join-Path $work 'unpacked'
            try {
                Expand-Archive -LiteralPath $zip -DestinationPath $unpacked
            } catch {
                throw "could not unpack $asset ($($_.Exception.Message))"
            }
            $top = @(Get-ChildItem -LiteralPath $unpacked -Directory)
            if ($top.Count -ne 1 -or -not (Test-Path -LiteralPath (Join-Path $top[0].FullName 'bin\nvim.exe'))) {
                throw "unexpected layout in $asset (no single top folder with bin\nvim.exe)"
            }
            $probe = Invoke-Native (Join-Path $top[0].FullName 'bin\nvim.exe') @('--version')
            if ($probe.Code -ne 0) {
                throw "unpacked nvim.exe does not run on this machine (exit $($probe.Code))"
            }
            Move-Item -LiteralPath $top[0].FullName -Destination $installDir
            Write-Step "neovim - downloaded and verified ($(Get-Elapsed $watch), unpacked to $installDir)"
        } finally {
            Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $pathResult = Add-UserPath $binDir
    Write-Step "neovim - installed via official zip ${nvimVersion}: $exe; PATH dir $binDir ($pathResult)"
    return $exe
}

# Asks nvim itself where its config and data dirs are, so XDG_* overrides
# and Windows defaults (%LOCALAPPDATA%\nvim, nvim-data) match what it loads.
function Get-NvimDirs([string]$Exe) {
    $tmp = [IO.Path]::GetTempFileName()
    try {
        $vimPath = $tmp -replace "'", "''"
        $run = Invoke-Native $Exe @('--headless', '--clean', '-c', "call writefile([stdpath('config'), stdpath('data')], '$vimPath')", '-c', 'qa!')
        $lines = @([IO.File]::ReadAllLines($tmp))
        if ($run.Code -ne 0 -or $lines.Count -lt 2) {
            throw "could not ask nvim for its config/data dirs (exit $($run.Code)): $($run.Output -join ' ')"
        }
        return @{ Config = $lines[0]; Data = $lines[1] }
    } finally {
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    }
}

function Get-InitStub([string]$RepoInit) {
    $vimPath = ($RepoInit -replace '\\', '/') -replace "'", "''"
    return "`" dotfiles: Windows refused a symlink, so this stub loads the real config.`n" +
        "execute 'source ' . fnameescape('$vimPath')`n"
}

# 'ok' | 'create' | 'conflict' for <nvim config>\init.vim.
function Get-InitLinkState([string]$Link, [string]$RepoInit) {
    # Get-Item (not Test-Path) so a dangling symlink counts as existing.
    $item = Get-Item -LiteralPath $Link -Force -ErrorAction SilentlyContinue
    if (-not $item) { return 'create' }
    if ($item.LinkType -eq 'SymbolicLink' -and @($item.Target)[0] -eq $RepoInit) { return 'ok' }
    if ($item.LinkType -eq $null -and [IO.File]::ReadAllText($Link) -eq (Get-InitStub $RepoInit)) { return 'ok' }
    return 'conflict'
}

# 'ok' | 'create' | 'conflict' for the dot-source line in the PowerShell profile.
function Get-ProfileHookState([string]$PsProfile, [string]$HookLine) {
    if (-not (Test-Path -LiteralPath $PsProfile)) { return 'create' }
    $marked = @([IO.File]::ReadAllLines($PsProfile) | Where-Object { $_.TrimEnd().EndsWith($ProfileMarker) })
    if ($marked -contains $HookLine) { return 'ok' }
    if ($marked.Count -gt 0) { return 'conflict' }
    return 'create'
}

# Writes ~/.dotfiles-profile, then links init.vim and hooks the PowerShell
# profile. Both targets are checked first; on a conflict nothing is changed
# except the profile file (same order as install.sh).
function Set-DotfilesLinks([string]$NvimExe, [string]$ProfileName) {
    [IO.File]::WriteAllText($ProfileFile, "$ProfileName`n", (New-Object Text.UTF8Encoding $false))
    $readBack = ([IO.File]::ReadAllText($ProfileFile)).Trim()
    if ($readBack -ne $ProfileName) { throw "$ProfileFile reads back as '$readBack', expected '$ProfileName'" }
    Write-Step "wrote $ProfileFile (1 line): $ProfileName"

    $dirs = Get-NvimDirs $NvimExe
    $initLink = Join-Path $dirs.Config 'init.vim'
    $repoInit = Join-Path $DotfilesRoot 'nvim\init.vim'
    $psProfile = $PROFILE.CurrentUserAllHosts
    $hookLine = ". '" + ((Join-Path $DotfilesRoot 'powershell\profile.ps1') -replace "'", "''") + "'  $ProfileMarker"

    $initState = Get-InitLinkState $initLink $repoInit
    $hookState = Get-ProfileHookState $psProfile $hookLine
    Write-Step "link $initLink`: $initState -> $repoInit"
    Write-Step "hook $psProfile`: $hookState -> $hookLine"
    if ($initState -eq 'conflict') {
        throw "$initLink exists and is neither a symlink nor the dotfiles stub for $repoInit; move it away and re-run (no links changed)"
    }
    if ($hookState -eq 'conflict') {
        throw "$psProfile already has a line ending in '$ProfileMarker' that differs from: $hookLine; fix or remove it and re-run (no links changed)"
    }

    if ($initState -eq 'create') {
        New-Item -ItemType Directory -Path $dirs.Config -Force | Out-Null
        try {
            New-Item -ItemType SymbolicLink -Path $initLink -Value $repoInit | Out-Null
            Write-Step "link $initLink`: created symlink -> $repoInit"
        } catch {
            [IO.File]::WriteAllText($initLink, (Get-InitStub $repoInit), (New-Object Text.UTF8Encoding $false))
            Write-Step "link $initLink`: symlink not permitted ($($_.Exception.Message.Trim())); wrote a stub that sources $repoInit (turn on Developer Mode for a real link)"
        }
    }
    if ($hookState -eq 'create') {
        New-Item -ItemType Directory -Path (Split-Path -Parent $psProfile) -Force | Out-Null
        Add-Content -LiteralPath $psProfile -Value $hookLine -Encoding UTF8
        Write-Step "hook $psProfile`: added dot-source line"
    }

    $policy = Get-ExecutionPolicy
    if ($policy -eq 'Restricted' -or $policy -eq 'AllSigned') {
        Write-Step "warning - execution policy is $policy, so PowerShell will not load $psProfile. To allow it for your user: Set-ExecutionPolicy -Scope CurrentUser RemoteSigned"
    } else {
        Write-Step "execution policy $policy allows loading $psProfile"
    }
    return $dirs
}

function Install-VimPlug([string]$NvimExe, $Dirs, $Pins) {
    $git = Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $git) { throw 'vim-plug - git is required to clone plugins; install git and re-run' }

    $dest = Join-Path $Dirs.Data 'site\autoload\plug.vim'
    $expected = $Pins['VIM_PLUG_SHA256']
    if ((Test-Path -LiteralPath $dest) -and (Get-Sha256 $dest) -eq $expected) {
        Write-Step "vim-plug - already present at $dest"
    } else {
        if (Test-Path -LiteralPath $dest) { Write-Step "vim-plug - replacing $dest (checksum mismatch)" }
        $url = "https://raw.githubusercontent.com/junegunn/vim-plug/$($Pins['VIM_PLUG_COMMIT'])/plug.vim"
        $parent = Split-Path -Parent $dest
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
        $work = New-WorkDir $parent
        try {
            $watch = [Diagnostics.Stopwatch]::StartNew()
            Write-Step "vim-plug - downloading $url"
            $tmp = Join-Path $work 'plug.vim'
            Invoke-Download $url $tmp
            $actual = Get-Sha256 $tmp
            if ($actual -ne $expected) { throw "vim-plug - sha256 mismatch (expected $expected, got $actual)" }
            Move-Item -LiteralPath $tmp -Destination $dest -Force
            Write-Step "vim-plug - installed $dest ($(Get-Elapsed $watch))"
        } finally {
            Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $watch = [Diagnostics.Stopwatch]::StartNew()
    # The bang moves an installed plugin to a changed commit pin; without it
    # the plugin stays where it is.
    Write-Step 'vim-plug - running nvim --headless "+PlugInstall! --sync" +qa'
    $run = Invoke-Native $NvimExe @('--headless', '+PlugInstall! --sync', '+qa')
    if ($run.Code -ne 0) {
        throw "vim-plug - PlugInstall failed (nvim exit $($run.Code)); output:`n  $($run.Output -join "`n  ")"
    }
    Write-Step "vim-plug - PlugInstall pass finished ($(Get-Elapsed $watch)); checking plugin directories and pins"

    # Single quotes only: Windows PowerShell mangles " in native arguments.
    # +cq only runs when the check could not quit by itself.
    $check = ((Join-Path $DotfilesRoot 'nvim\check-plugins.vim') -replace '\\', '/') -replace "'", "''"
    $verify = Invoke-Native $NvimExe @('--headless', "+execute 'source' fnameescape('$check')", '+cq')
    if ($verify.Code -ne 0) {
        throw "vim-plug - plugins are missing or not at their pinned commit (nvim exit $($verify.Code)); output:`n  $($verify.Output -join "`n  ")"
    }
    Write-Step "vim-plug - PlugInstall verified ($(Get-Elapsed $watch) total)"
}

function Invoke-Main {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    Write-Step 'step 1/5 detect OS - starting'
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
        throw 'this installer is for Windows; on macOS / Linux run ./install.sh'
    }
    Write-Step "step 1/5 detect OS - done (os=windows, $(Get-Elapsed $watch))"
    $pins = Read-Pins

    $watch = [Diagnostics.Stopwatch]::StartNew()
    Write-Step 'step 2/5 select profile - starting'
    $profileName = Read-ProfileChoice
    Write-Step "selected profile=$profileName"
    if ($profileName -eq 'server') {
        throw "profile server is only allowed on linux (detected OS=windows); did not write $ProfileFile"
    }
    Write-Step "step 2/5 select profile - done ($(Get-Elapsed $watch))"

    # Neovim comes before the profile write: if it fails, ~/.dotfiles-profile
    # is left exactly as it was.
    $watch = [Diagnostics.Stopwatch]::StartNew()
    Write-Step 'step 3/5 ensure Neovim - starting'
    try {
        $nvimExe = Install-Neovim $pins
    } catch {
        throw "neovim - $($_.Exception.Message) (at step 3/5, $(Get-Elapsed $watch)); did not write $ProfileFile or create links"
    }
    Write-Step "step 3/5 ensure Neovim - done ($(Get-Elapsed $watch))"

    $watch = [Diagnostics.Stopwatch]::StartNew()
    Write-Step 'step 4/5 write profile and link config - starting'
    $dirs = Set-DotfilesLinks $nvimExe $profileName
    Write-Step "step 4/5 write profile and link config - done ($(Get-Elapsed $watch))"

    $watch = [Diagnostics.Stopwatch]::StartNew()
    Write-Step 'step 5/5 vim-plug and Neovim plugins - starting'
    if ($profileName -eq 'portable') {
        Write-Step 'vim-plug - skipped (profile portable)'
    } else {
        try {
            Install-VimPlug $nvimExe $dirs $pins
        } catch {
            throw "$($_.Exception.Message) (at step 5/5); $ProfileFile and links are already in place - fix the error above and re-run"
        }
    }
    Write-Step "step 5/5 vim-plug and Neovim plugins - done ($(Get-Elapsed $watch))"
    Write-Step "complete - profile=$profileName os=windows"
}

try {
    Invoke-Main
} catch {
    Write-Host "dotfiles install: stopped - $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
