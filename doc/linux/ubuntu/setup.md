# ubuntu setup

read this to learn manual set up for neovim on ubuntu. if you are looking for a quick install , just use [bootstrap.sh](install/boostrap.sh). read more [here](install/README.md).

install the following:

## base

the following dependencies are needed for multliple plugins:

```bash
sudo apt install curl unzip yarn

# python
sudo apt install python3 python3-pip

# node and npm, many LSP need this
curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -
sudo apt install nodejs

# tree-sitter-cli (nvim-treesitter) and stylua (lua formatting) are not installed here.
# install/bootstrap.sh puts pinned versions in ~/.local/share/nvim/bootstrap/bin , which
# only nvim has on its PATH
./install/bootstrap.sh
```

usually , we install formatters / LSP tools through mason , which is automatically handled by the plugins. but installing `stylua` through mason leads `nvim-lspconfig` to launch it as an LSP server , even though we only want to use it as a formatter. this causes errors , hence bootstrap installs it instead (see `install/README.md`).

### telescope.nvim

```bash
sudo apt install ripgrep
```

## for LaTeX

```bash
# good pdf viewer with hot reloading
sudo apt install zathura zathura-pdf-mupdf

# if issues with mupdf backend , install poppler
sudo apt install zathura-pdf-poppler

# full tex live , includes all major latex packages. ~4-5GB
sudo apt install texlive-full

# for SVG support
sudo apt install inkscape
```

## for jupyter notebooks

the plugins inside `lua/notebooks/` are only needed if you want to render and execute code inside jupyter notebooks or quarto/markdown files. note that i haven't tested this out for ubuntu yet , only arch.. so it may not work but i believe in your ability to fix it :)

install the following dependendies:

### image.nvim

```bash
# for magick_cli
sudo apt install luarocks imagemagick libmagick++-dev
# for magick_rock
sudo apt install libmagickwand-dev lua5.1 liblua5.1-0-dev
```

### molten.nvim

the venv is created with [uv](https://github.com/astral-sh/uv) at `<venv_path>/neovim`, where `venv_path` comes from `.localsettings.json`:

```json
"venv_path": "$envdir"
```

it can be a plain path or use variables like `$envdir` (see [venv_path](../../../install/README.md#venv_path)).

```bash
# create a virtual environment (uv downloads python 3.14 if it isn't installed)
uv venv --python 3.14 "$envdir/neovim" # path matters , must match venv_path

# install the following deps (uv venvs have no pip inside , use uv pip)
uv pip install --python ~/.envs/neovim/bin/python pynvim jupyter_client cairosvg plotly kaleido pnglatex pyperclip nbformat jupytext jupyter jupyterlab
```

`install/molten.sh` does both steps for you.

you will also need quarto cli:

```bash
# get latest release
wget https://github.com/quarto-dev/quarto-cli/releases/download/v1.6.40/quarto-1.6.40-linux-amd64.deb

# install
sudo dpkg -i quarto-1.6.40-linux-amd64.deb
```

molten is a remote plugin so now you must run `:UpdateRemotePlugins` command in `nvim` , which should output:

```bash
remote/host: python3 host registered plugins ['molten']
remote/host: generated rplugin manifest: $HOME/.local/share/nvim/rplugin.vim
```

if you have python3 issues , make sure your `venv_path` points to an existing virtual environment with the required deps listed above.
