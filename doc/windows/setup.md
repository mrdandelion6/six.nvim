# windows setup

everything is set up from powershell with `install/bootstrap.ps1`. it works in the windows powershell that comes with windows (5.1) , doesn't need admin , and doesn't need msys2. missing tools come from [scoop](https://scoop.sh) , which installs per user.

## install

clone the config to where nvim looks for it on windows:

```powershell
git clone <this repo> $env:LOCALAPPDATA\nvim
```

then from a **normal (non admin)** powershell:

```powershell
cd $env:LOCALAPPDATA\nvim
powershell -ExecutionPolicy Bypass -File install\bootstrap.ps1
```

`-ExecutionPolicy Bypass` is needed because windows blocks unsigned scripts by default. it only applies to this one run.

if scoop isn't installed , bootstrap asks to install it. at the end it prints a **notes** section with anything you should look at , then:

1. open a new terminal , so PATH changes from scoop are picked up
2. open nvim , lazy installs the plugins
3. run `:TSUpdate`

it's safe to run again. it never upgrades or removes something that's already installed.

## what gets installed

| tool                                          | how                                                                                             | version check    |
| --------------------------------------------- | ----------------------------------------------------------------------------------------------- | ---------------- |
| scoop                                         | asks first , then the official installer                                                        | exists           |
| git , uv , fd , fzf , ripgrep , zoxide , make | scoop , if missing                                                                              | exists           |
| nvim                                          | scoop `neovim` , if missing                                                                     | `NVIM_MIN`       |
| node + npm                                    | scoop `nodejs-lts` , if missing. an older node is only reported , other projects may rely on it | `NODE_MIN_MAJOR` |
| tree-sitter , stylua                          | pinned windows release in `%LOCALAPPDATA%\nvim-data\bootstrap\bin`                              | exact pin        |

versions come from the same `install/versions.env` as the linux bootstrap. `init.lua` puts the nvim-only bin dir first on nvim's PATH , so the pinned tree-sitter and stylua always win inside nvim.

## c compiler

treesitter compiles its parsers with a c compiler. on windows the tree-sitter cli calls msvc's `cl.exe` unless `CC` names another one , so nvim sets `CC` to the first of gcc , clang or zig it finds (`set_compiler` in `lua/core/platform.lua` , a `CC` you set yourself wins).

bootstrap only checks for a compiler , it doesn't install one since it's a big choice. if none is found , pick one and run `:TSUpdate` after:

- `scoop install mingw` gives gcc , self contained. the usual choice
- `pacman -S mingw-w64-ucrt-x86_64-gcc` is gcc from msys2. needs `C:\msys64\ucrt64\bin` on your windows PATH , which also exposes anything else you install into ucrt64
- `scoop install zig` is small and acts as a c compiler (nvim uses it as `zig cc`)
- `scoop install llvm` gives clang , but it's large
- msvc build tools (microsoft's compiler) are several GB , and `cl.exe` only works inside the developer prompt , so nvim usually can't find it

## the shell in :terminal

if msys2 is installed at `C:\msys64` , `:terminal` runs its bash (and fish , if you use my [.dotfiles](https://github.com/mrdandelion6/.dotfiles)). otherwise it's powershell. see `set_shell` in `lua/core/platform.lua`. the msys2 setup itself is in my [.winfiles](https://github.com/mrdandelion6/.winfiles) readme.

## windows 10 terminal quirks

nvim's `:terminal` goes through the console layer built into windows (conpty). on windows 10 that version is old , and nvim can't load a newer one the way wezterm does. so inside nvim terminals:

- programs that redraw the screen in place (ex. claude code) lose their scrollback , `gg` only reaches the top of the screen. run those in a wezterm tab or split instead
- some escape codes it doesn't understand get printed as text (stray `\` or letters). my .dotfiles already work around the ones fish and fastfetch send
- the terminal header showing the pwd (OSC 51 from the shell) may or may not get through

windows 11's built in console layer is much newer and should fix all of these.

## not supported on windows

- **molten (jupyter notebooks)** and **latex** are linux only. i don't plan on ever adding them on windows
- because of that there's no python venv on windows. `venv_path` in `.localsettings.json` is ignored there
