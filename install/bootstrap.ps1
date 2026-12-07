# bootstrap.ps1 - neovim dev environment setup for windows
# works in windows powershell 5.1 (built into windows) and powershell 7. doesn't need
# msys2 or admin. missing tools come from scoop , which installs per user.
#
# usage (from a normal , non admin powershell):
#   powershell -ExecutionPolicy Bypass -File install\bootstrap.ps1
#
# molten (jupyter) and latex are linux only , this script doesn't set them up.
# see doc/windows/setup.md

$ErrorActionPreference = 'Stop'
# powershell 5.1 defaults to old tls , github needs 1.2
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

# ============================================================
#  OUTPUT
# ============================================================
function Write-Info($msg)    { Write-Host '[info] ' -ForegroundColor Blue -NoNewline; Write-Host $msg }
function Write-Ok($msg)      { Write-Host '[ok] ' -ForegroundColor Green -NoNewline; Write-Host $msg }
function Write-Warn($msg)    { Write-Host '[warn] ' -ForegroundColor Yellow -NoNewline; Write-Host $msg }
function Write-Err($msg)     { Write-Host '[error] ' -ForegroundColor Red -NoNewline; Write-Host $msg }

# notes are collected and printed together at the end
$script:Notes = New-Object System.Collections.Generic.List[string]
function Add-Note($msg) { $script:Notes.Add($msg) }

function Read-YesNo($question) {
    while ($true) {
        $answer = Read-Host "$question [y/N]"
        if ($answer -match '^[Yy]') { return $true }
        if ($answer -eq '' -or $answer -match '^[Nn]') { return $false }
        Write-Host 'please answer y or n'
    }
}

# ============================================================
#  VERSIONS
# ============================================================
# same pins as bootstrap.sh. versions.env is plain KEY="value" lines
function Read-Versions($path) {
    $versions = @{}
    foreach ($line in Get-Content $path) {
        if ($line -match '^\s*([A-Z0-9_]+)\s*=\s*"?([^"#]*)"?') {
            $versions[$Matches[1]] = $Matches[2].Trim()
        }
    }
    return $versions
}

# first x.y.z (or x.y) in `<cmd> --version` , e.g. "NVIM v0.12.6" -> 0.12.6
function Get-ToolVersion($cmd) {
    # a bare name runs the same program Find-Exe picked , not a wrapper script
    if ($cmd -notmatch '[\\/]') {
        $exe = Find-Exe $cmd
        if (-not $exe) { return $null }
        $cmd = $exe.Source
    }
    try {
        $out = & $cmd --version 2>$null | Out-String
    } catch {
        return $null
    }
    if ($out -match '(\d+\.\d+(\.\d+)?)') { return $Matches[1] }
    return $null
}

# true if version $have >= version $need
function Test-VersionAtLeast($have, $need) {
    try {
        return ([version]$have) -ge ([version]$need)
    } catch {
        return $false
    }
}

# ============================================================
#  PATHS
# ============================================================
# where nvim keeps its config and data on windows (what stdpath() returns)
function Get-NvimConfigDir {
    if ($env:XDG_CONFIG_HOME) { return Join-Path $env:XDG_CONFIG_HOME 'nvim' }
    return Join-Path $env:LOCALAPPDATA 'nvim'
}
function Get-NvimDataDir {
    if ($env:XDG_DATA_HOME) { return Join-Path $env:XDG_DATA_HOME 'nvim-data' }
    return Join-Path $env:LOCALAPPDATA 'nvim-data'
}

# reload PATH from the registry , so tools installed during this run are found
function Update-SessionPath {
    $machine = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $user = [Environment]::GetEnvironmentVariable('Path', 'User')
    $env:Path = "$machine;$user"
}

# first program on PATH windows can run directly (.exe , .cmd , ...). skips files without
# an extension , like the bash wrapper scripts .dotfiles links into ~/.local/bin
function Find-Exe($name) {
    $exts = ($env:PATHEXT -split ';') | Where-Object { $_ }
    return Get-Command $name -CommandType Application -All -ErrorAction SilentlyContinue |
        Where-Object { $exts -contains $_.Extension.ToUpper() } |
        Select-Object -First 1
}

function Test-Command($name) {
    return [bool](Find-Exe $name)
}

# ============================================================
#  CHECKS
# ============================================================
function Assert-NotAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Err 'this powershell is running as admin. run bootstrap from a normal powershell instead.'
        Write-Host '  scoop installs per user and refuses to run as admin , and tools installed from an'
        Write-Host '  admin shell can end up owned by the admin account'
        exit 1
    }
}

# ============================================================
#  SCOOP
# ============================================================
function Install-ScoopIfMissing {
    if (Test-Command scoop) {
        Write-Ok 'scoop already installed'
        return
    }

    Write-Warn 'scoop is not installed'
    Write-Host '  scoop is needed to install every tool this script uses (neovim , node , ripgrep , fd , ...).'
    Write-Host "  it installs for your user only and doesn't need admin"
    if (-not (Read-YesNo 'install scoop now?')) {
        Write-Err 'scoop is required. install it yourself , then run bootstrap again:'
        Write-Host '  Set-ExecutionPolicy RemoteSigned -Scope CurrentUser'
        Write-Host '  irm get.scoop.sh | iex'
        exit 1
    }

    Write-Info 'installing scoop...'
    # only affects the current user , scoop's installer needs it
    Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
    Invoke-RestMethod -UseBasicParsing get.scoop.sh | Invoke-Expression
    Update-SessionPath
    if (-not (Test-Command scoop)) {
        Write-Err 'scoop was installed but is not on PATH yet. open a new powershell and run bootstrap again'
        exit 1
    }
    Write-Ok 'scoop installed'
}

# install a scoop package if its command is missing. an existing install is kept , no
# matter where it came from
function Install-Tool($cmd, $package) {
    if (Test-Command $cmd) {
        $path = (Find-Exe $cmd).Source
        Write-Ok "$cmd already installed: $path ($(Get-ToolVersion $cmd))"
        return
    }
    Write-Info "installing $package with scoop..."
    scoop install $package
    Update-SessionPath
    if (Test-Command $cmd) {
        Write-Ok "$cmd installed ($(Get-ToolVersion $cmd))"
    } else {
        Write-Err "scoop install $package finished , but $cmd still isn't found"
        Add-Note "$cmd is missing. scoop install $package didn't make it available , see the output above"
    }
}

# ============================================================
#  NEOVIM AND NODE (have minimum versions)
# ============================================================
function Install-Neovim($min) {
    Install-Tool nvim neovim
    if (-not (Test-Command nvim)) { return }
    $have = Get-ToolVersion nvim
    if (-not (Test-VersionAtLeast $have $min)) {
        $path = (Find-Exe nvim).Source
        Write-Warn "nvim $have is older than the minimum $min"
        Add-Note "nvim $have at $path is older than the minimum $min. if it's from scoop , run: scoop update neovim"
    }
}

function Install-Node($minMajor) {
    # lts is the stable line that mason's language servers target
    Install-Tool node nodejs-lts
    if (-not (Test-Command node)) { return }
    $have = Get-ToolVersion node
    $major = [int]($have -split '\.')[0]
    if ($major -lt [int]$minMajor) {
        $path = (Find-Exe node).Source
        Write-Warn "node $have is older than the minimum $minMajor"
        Add-Note "node $have at $path is older than the minimum $minMajor. bootstrap leaves an existing node alone since other projects may rely on it. upgrade it yourself (with scoop: scoop update nodejs-lts)"
    }
    if (-not (Test-Command npm)) {
        Add-Note "node is installed but npm isn't. mason needs it for npm based language servers"
    }
}

# ============================================================
#  NVIM-ONLY TOOLS (tree-sitter , stylua)
# ============================================================
# only nvim uses these , so the pinned version goes into nvim's own bin dir. init.lua puts
# that dir first on nvim's PATH. bootstrap owns the dir , so a copy that doesn't match the
# pin is replaced
function Install-NvimOnlyTool($cmd, $version, $url, $binDir) {
    $target = Join-Path $binDir "$cmd.exe"
    if ((Test-Path $target) -and ((Get-ToolVersion $target) -eq $version)) {
        Write-Ok "$cmd $version already in $binDir"
    } else {
        Save-NvimOnlyTool $cmd $version $url $target $binDir
    }
    Write-StrayCopies $cmd $target
}

# copies of $cmd elsewhere on PATH aren't used by nvim anymore (the one in nvim's bin dir
# comes first there). point them out with how to remove them
function Write-StrayCopies($cmd, $target) {
    $exts = ($env:PATHEXT -split ';') | Where-Object { $_ }
    $copies = Get-Command $cmd -CommandType Application -All -ErrorAction SilentlyContinue |
        Where-Object { $exts -contains $_.Extension.ToUpper() -and $_.Source -ne $target }
    foreach ($copy in $copies) {
        Write-Warn "$cmd also found at $($copy.Source) , nvim doesn't use it"
        Add-Note "$cmd at $($copy.Source) is unused by nvim (it uses $target). you probably want to remove it , unless you use it for something else: $(Get-RemovalHint $copy.Source)"
    }
}

# a command that removes the program at $path , based on what installed it
function Get-RemovalHint($path) {
    if ($path -match '\\mason\\bin\\([^\\.]+)') {
        return ":MasonUninstall $($Matches[1]) (inside nvim)"
    }
    # npm global shims (.cmd) point into node_modules\<package>
    if ($path -match '\.cmd$') {
        $shim = Get-Content $path -Raw -ErrorAction SilentlyContinue
        if ($shim -match 'node_modules\\(@[^\\]+\\[^\\]+|[^\\]+)') {
            return "npm uninstall -g $($Matches[1] -replace '\\', '/')"
        }
    }
    # scoop shims have a .shim file next to them naming the app
    $shimFile = [IO.Path]::ChangeExtension($path, '.shim')
    if (Test-Path $shimFile) {
        if ((Get-Content $shimFile -Raw) -match '\\apps\\([^\\]+)\\') {
            return "scoop uninstall $($Matches[1])"
        }
    }
    if ($path -match '\\scoop\\apps\\([^\\]+)\\') {
        return "scoop uninstall $($Matches[1])"
    }
    return "delete $path"
}

function Save-NvimOnlyTool($cmd, $version, $url, $target, $binDir) {
    Write-Info "installing $cmd v$version to $binDir..."
    New-Item -ItemType Directory -Force $binDir | Out-Null
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("nvim-bootstrap-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Force $tmp | Out-Null
    try {
        $file = Join-Path $tmp ([IO.Path]::GetFileName($url))
        Invoke-WebRequest -UseBasicParsing $url -OutFile $file
        if ($file.EndsWith('.zip')) {
            Expand-Archive $file -DestinationPath $tmp -Force
            $exe = Get-ChildItem $tmp -Recurse -Filter "$cmd.exe" | Select-Object -First 1
            if (-not $exe) { throw "$cmd.exe not found in the download" }
            Copy-Item $exe.FullName $target -Force
        } elseif ($file.EndsWith('.gz')) {
            $in = [IO.File]::OpenRead($file)
            $out = [IO.File]::Create($target)
            $gz = New-Object IO.Compression.GZipStream($in, [IO.Compression.CompressionMode]::Decompress)
            try { $gz.CopyTo($out) } finally { $gz.Dispose(); $out.Dispose(); $in.Dispose() }
        }
        Write-Ok "$cmd installed: $(& $target --version)"
    } catch {
        Write-Err "$cmd download failed: $_"
        Add-Note "$cmd wasn't installed. the download from $url failed , see the output above"
    } finally {
        Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
    }
}

# ============================================================
#  C COMPILER
# ============================================================
# treesitter parsers are compiled with a c compiler. picking one is a big choice , so
# bootstrap only checks and explains the options
function Test-Compiler {
    foreach ($cmd in 'gcc', 'clang', 'cc', 'zig') {
        if (Test-Command $cmd) {
            Write-Ok "c compiler found: $cmd ($((Find-Exe $cmd).Source))"
            return
        }
    }
    Write-Warn 'no c compiler found , treesitter parsers will fail to compile until you install one'
    Add-Note (@(
        'no c compiler found. treesitter needs one to compile parsers. pick one , install it , then run :TSUpdate in nvim:'
        '    scoop install mingw   - gcc , self contained , the usual choice (recommended)'
        '    pacman -S mingw-w64-ucrt-x86_64-gcc   - gcc from msys2 , needs C:\msys64\ucrt64\bin on your windows PATH'
        '    scoop install zig     - small , acts as a c compiler (nvim uses it as "zig cc")'
        '    scoop install llvm    - clang , large'
        "    msvc build tools      - microsoft's compiler , several GB , and cl.exe only works in the developer prompt"
    ) -join "`n")
}

# ============================================================
#  CONFIG
# ============================================================
function Install-Config($configDir) {
    if (Test-Path $configDir) {
        Write-Ok "nvim config already at $configDir"
    } else {
        $url = Read-Host 'enter your nvim config git repo URL (or press enter to skip)'
        if ($url) {
            git clone $url $configDir
            Write-Ok 'nvim config cloned'
        } else {
            Write-Warn 'skipping config clone'
            return
        }
    }

    $settings = Join-Path $configDir '.localsettings.json'
    $template = Join-Path $configDir '.localsettings_template.json'
    if (-not (Test-Path $settings) -and (Test-Path $template)) {
        Copy-Item $template $settings
        Write-Ok 'created .localsettings.json from the template'
    }
}

# ============================================================
#  LINKS
# ============================================================
# the shell hooks and claude skills in the config , linked to where their programs read
# them. nvim makes the same links on startup (lua/core/links.lua) , this makes them right
# away. each folder's link.lua runs by hand too: nvim -l <config>\shell\link.lua
function Install-Links($configDir) {
    $nvim = Find-Exe nvim
    if (-not $nvim -or -not (Test-Path $configDir)) {
        Write-Warn 'skipping links (no nvim or no config yet) , nvim makes them on its first start'
        return
    }
    foreach ($folder in 'shell', 'claude') {
        $script = Join-Path $configDir "$folder\link.lua"
        if (Test-Path $script) {
            & $nvim.Source -l $script
            if ($LASTEXITCODE -ne 0) { Write-Warn "linking $folder\ failed" }
        }
    }
}

# ============================================================
#  MAIN
# ============================================================
function Main {
    Write-Host ''
    Write-Host '========================================' -ForegroundColor Blue
    Write-Host '     neovim bootstrap script (windows)  ' -ForegroundColor Blue
    Write-Host '========================================' -ForegroundColor Blue
    Write-Host ''

    Assert-NotAdmin
    $v = Read-Versions (Join-Path $PSScriptRoot 'versions.env')

    Install-ScoopIfMissing
    Install-Tool git git
    Install-Config (Get-NvimConfigDir)

    Install-Neovim $v.NVIM_MIN
    Install-Links (Get-NvimConfigDir)
    Install-Node $v.NODE_MIN_MAJOR
    Install-Tool uv uv
    Install-Tool fd fd
    Install-Tool fzf fzf
    Install-Tool rg ripgrep
    Install-Tool zoxide zoxide
    # plugins that build something (e.g. telescope-fzf-native)
    Install-Tool make make

    $binDir = Join-Path (Get-NvimDataDir) 'bootstrap\bin'
    Install-NvimOnlyTool tree-sitter $v.TREE_SITTER_VERSION `
        "https://github.com/tree-sitter/tree-sitter/releases/download/v$($v.TREE_SITTER_VERSION)/tree-sitter-windows-x64.gz" `
        $binDir
    Install-NvimOnlyTool stylua $v.STYLUA_VERSION `
        "https://github.com/JohnnyMorganz/StyLua/releases/download/v$($v.STYLUA_VERSION)/stylua-windows-x86_64.zip" `
        $binDir

    Test-Compiler

    if ($script:Notes.Count -gt 0) {
        Write-Host ''
        Write-Host '========================================' -ForegroundColor Yellow
        Write-Host '   notes                                ' -ForegroundColor Yellow
        Write-Host '========================================' -ForegroundColor Yellow
        foreach ($note in $script:Notes) { Write-Host "- $note" }
    }

    Write-Host ''
    Write-Host '========================================' -ForegroundColor Green
    Write-Host '   done!                                ' -ForegroundColor Green
    Write-Host '========================================' -ForegroundColor Green
    Write-Host ''
    Write-Host 'next steps:'
    Write-Host '  1. open a new terminal , so PATH changes from scoop are picked up'
    Write-Host '  2. open nvim , lazy will auto-install plugins'
    Write-Host '  3. run :TSUpdate inside nvim'
    Write-Host ''
}

Main
