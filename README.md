# six.nvim ![Version](https://img.shields.io/badge/version-3.3-blue)

welcome to my custom configuration for neovim. this configuration was originally forked from **kickstart.nvim** but has been greatly changed.

![Screenshot](samples/3.0.png)

## latest changes

### v3.3

- **agents**: `<leader>ccc` / `<leader>cco` / `<leader>ccr` run claude in the cwd (`<leader>ca*` for antigravity's agy) , `<leader>fc` picks an open one. they can drive this nvim through the `nvim` skill. see [agents.md](doc/features/agents.md)
- **terminal picker**: `<leader>ft` finds open terminals by bufnr , cwd and what runs in them. `:TermName` names one
- **winbar**: buffer numbers in red before each name
- **keymaps**: new `<leader>a` actions group (rename , code action , format , header / source) , find commands is `<leader>f:` , `<leader>fg` searches hidden files

see more in [CHANGELOG.md](CHANGELOG.md)

## setup

you'll need neovim and a few tools on PATH (git , node , python , some c compiler , ripgrep , fd , zoxide and some others). the [install guide](install/README.md#what-gets-installed) lists all of them.

the quickest way is [bootstrap.sh](install/bootstrap.sh) , which installs what's missing , with or without sudo (without it , base tools like git and gcc are only checked). see [here](install/README.md) for how to run it. to set things up by hand instead , follow the guide for your distro:

- [arch](doc/linux/arch/setup.md)
- [ubuntu](doc/linux/ubuntu/setup.md)
- [rocky](install/README.md#rocky--rhel-notes)

on **windows** , run [bootstrap.ps1](install/bootstrap.ps1) from powershell instead , see the [windows guide](doc/windows/setup.md). i have pretty good support for it.

## features

this is an all purpose configuration with a focus on coding in many different programming languages. some of the bigger features have their own docs in [doc/features](doc/features):

- [colemak-dh layout](doc/features/colemak_layout.md): swap between colemak-dh and qwerty movement keys instantly
- [local settings](doc/features/local_settings.md): per machine settings in `.localsettings.json`
- [notebooks](doc/features/notebooks.md): run jupyter code cells in `.ipynb` , `.md` and `.qmd` files (linux only)
- [latex](doc/features/latex.md): write and compile latex in neovim (linux only)
- [agents](doc/features/agents.md): run claude code or agy in terminal buffers and let them drive this nvim (buffers , windows , commands). skipped without either installed
- [zoxide picker](doc/features/zoxide.md): jump anywhere with zoxide from `<leader>fe` , then find files , grep , open oil / fugitive or chain into another jump. also marks extra folders for `<leader>ff` / `<leader>fg`

## files

you can find a breakdown of my files and what they are used for in [doc/files.md](doc/files.md).

## terminal & background

i use wezterm for my terminal since it works well for both linux and windows. you can find my configuration for wezterm on arch in my [.dotfiles repo](https://github.com/mrdandelion6/.dotfiles) , and for windows in [.winfiles repo](https://github.com/mrdandelion6/.winfiles).

reach out to me with any questions.
