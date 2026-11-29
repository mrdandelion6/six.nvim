# six.nvim ![Version](https://img.shields.io/badge/version-3.0-blue)

welcome to my custom configuration for neovim. this configuration was originally forked from **kickstart.nvim** but has been greatly changed.

![Screenshot](samples/3.0.png)

## latest changes

### v3.0

- **bootstrap installers**: one command sets everything up. `install/bootstrap.sh` for arch , ubuntu/debian and rocky/rhel (with or without sudo) , `install/bootstrap.ps1` for windows. versions are pinned in `install/versions.env`
- **much better windows support**: no admin or msys2 needed , missing tools come from scoop. `:terminal` uses msys2 bash when installed , treesitter parsers compile with gcc / clang / zig , and fuzzy finding works again. molten and latex stay linux only
- **neovim 0.12 and treesitter main**: moved off the archived treesitter `master` branch. tree-sitter and stylua are pinned in an nvim-only bin dir
- **fzf-lua instead of telescope**: faster finding with `fd` , zoxide + fd navigation with `<leader>fp` , command search with `<leader>fc`
- **memory and process picker**: the status line shows nvim's memory use , `<leader>fm` lists its child processes and can kill them
- **notebook improvements**: venv made with `uv` , non-blocking `.ipynb` saves and kernel startup , python cells formatted with ruff , images render again
- **local settings**: the keyboard layout lives in a shared `~/.config/editor/layout` , `venv_path` can use variables like `$envdir` , latex / molten / markdown images toggle per machine
- **terminals and yanking**: no terminal on startup , relative line numbers in terminals , `:Yp` / `:Yf` yank file paths , `<leader>y` yanks without newlines

see more in [CHANGELOG.md](CHANGELOG.md)

## setup

you will generally need the following dependencies installed and on PATH:

- curl
- unzip
- python
- python-pip
- nodejs
- npm
- ripgrep
- zoxide

you can do a quick install for one of the following distros by just running [bootstrap.sh](install/bootstrap.sh):

- [Arch](doc/linux/arch/setup.md)
- [Ubuntu](doc/linux/ubuntu/setup.md)
- [Rocky](install/README.md#rocky--rhel-notes)

see [here](install/README.md) for instructions on running the script.

on **windows** , run [bootstrap.ps1](install/bootstrap.ps1) from powershell instead , see the [windows guide](doc/windows/setup.md).

## features

this is an all purpose configuration with a focus on coding in many different programming languages. some of the bigger features have their own docs in [doc/features](doc/features):

- [colemak-dh layout](doc/features/colemak_layout.md): swap between colemak-dh and qwerty movement keys instantly
- [local settings](doc/features/local_settings.md): per machine settings in `.localsettings.json`
- [notebooks](doc/features/notebooks.md): run jupyter code cells in `.ipynb` , `.md` and `.qmd` files (linux only)
- [latex](doc/features/latex.md): write and compile latex in neovim (linux only)

## files

you can find a breakdown of my files and what they are used for in [doc/files.md](doc/files.md).

## terminal & background

i use wezterm for my terminal since it works well for both linux and windows. you can find my configuration for wezterm on arch in my [.dotfiles repo](https://github.com/mrdandelion6/.dotfiles) , and for windows in [.winfiles repo](https://github.com/mrdandelion6/.winfiles).

you can also find the background image i use for my terminal and my fastfetch configuration in my `.dotfiles` repo.

reach out to me with any questions.
