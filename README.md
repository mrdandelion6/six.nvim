# six.nvim ![Version](https://img.shields.io/badge/version-3.1-blue)

welcome to my custom configuration for neovim. this configuration was originally forked from **kickstart.nvim** but has been greatly changed.

![Screenshot](samples/3.0.png)

## latest changes

### v3.1

- **telescope fully removed**: lsp pickers (`gd` , `gr` , `<leader>fs` , ...) , breakpoints and sessions now use fzf-lua
- **git keymaps**: `<leader>gc` commits , `<leader>gp` pushes , preview hunk moved to `<leader>gh`
- **picker keys**: zoxide picker moved to `<leader>fz` , `<leader>fp` lists all pickers , `<leader>fs` is only symbols
- **sessions**: `<leader>sD` deletes all sessions , `<leader>ss` shows a `<C-d>` delete hint
- **molten keymaps**: `<localleader>ra` runs the cell and above , `<localleader>rh` / `rH` hide or show outputs
- **fixes**: windows no longer treats every file as a symlink , no deprecation warnings when saving sessions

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

reach out to me with any questions.
