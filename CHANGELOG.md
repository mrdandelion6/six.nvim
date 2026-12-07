# Change Log

### v3.3
- **Claude Code integration**: `<leader>cc` continues , `<leader>co` opens a new one and `<leader>cr` resumes claude in the cwd (also from `<leader>fe` with `cc` / `co` / `cr`). `<leader>fc` picks an open claude buffer , `<C-d>` deletes it. A new `nvim` skill lets claude see and change buffers , windows and run commands in the nvim it runs in. Skipped without `claude` installed. See [doc/features/claude.md](doc/features/claude.md).
- **Terminal picker**: `<leader>ft` lists open terminals (not claude ones) by bufnr , cwd and what runs in them right now , most recently used first. `:TermName <name>` names a terminal , `<C-d>` deletes it.
- **Git repo checks**: `<leader>gl` lists the repos you work on often (`common_git_checks` in `.localsettings.json` , plus this config and `notes_path`) with the state of each in front: `[clean]` , `[dirty]` , `[staged]` , `[merging]` ... and `↑n` / `↓n` for commits not pushed / pulled. Every repo is fetched first. `<CR>` opens its fugitive status , `<C-r>` checks again. See [common_git_checks](doc/features/local_settings.md#common_git_checks).
- **Gitignored files**: `<leader>ff` , `<leader>fg` , `<leader>fn` , `<leader>fl` and `ff` / `fg` from `<leader>fe` hide gitignored files when the folder they search is in a git repo. `<C-g>` shows them and hides them again (a grayed out hint says which). Outside a repo nothing changes. In `<leader>fg` , `<C-f>` is fzf-lua's switch between live grep and fuzzy filtering the results (was `<C-g>`).
- **Claude config skill**: A second skill , `nvim-config` , for when claude changes this config. It points it to the docs and [doc/guidelines](doc/guidelines/) , says what to update with a change , and has it apply the change to the running nvim (`apply.lua` reloads a `core/` module or a plugin and presses enter on the prompts that leaves) or tell you to restart when it can't.
- **Link scripts**: `shell/link.lua` and `claude/link.lua` list what each folder links where , and nvim's startup , the bootstrap scripts and you (`nvim -l ~/.config/nvim/shell/link.lua`) all run them. A link whose program isn't set up (no `~/.config/fish` , no `~/.claude`) is skipped with a warning (`:SuppressLinkWarning` hides it) instead of creating its folder. Without fish installed the fish hook is left out.
- **Winbar**: Each window shows its buffer number as a bold red `[12]` before the name. Claude terminals show `(claude) <folder>`.
- **Actions group**: New `<leader>a` group: `<leader>ar` rename (was `<leader>cn`) , `<leader>aa` code action (was `<leader>ca`) , `<leader>af` format file or selection , `<leader>ah` switch header / source for c / c++ / cuda. Multicursor moved to `<leader>v` , the color wheel is `:Colorwheel`.
- **Picker keys**: Find commands moved to `<leader>f:` (was `<leader>fc`). `<leader>fg` searches hidden files too , skipping `.git` , `node_modules` , `.venv` , lock files and the like.
- **Shell and links**: The shell hooks (`notify_nvim` , the `nvim_claude` wrapper) live in `shell/` now. `links.lua` links them and the skill into place on startup , warning instead of replacing what's there (`:SuppressLinkWarning`).
- **Fixes**: Terminals whose program sets a title showed the whole command as their name. Floating terminals (fzf-lua pickers) no longer get line numbers.

### v3.2
- **Zoxide picker**: `<leader>fe` (was `<leader>fz`) is rebuilt. The left pane is the zoxide list with scores , filtered by zoxide itself , and the bottom row is always where `e <query>` in the shell would go (the query as a folder first , then zoxide's best match). No match turns the query bold red. The right pane lists folders under the root with `fd` (4 deep , one filesystem) , and `<Tab>` / `<S-Tab>` cycle them into the query. `<Enter>` asks what to do with the folder: `ff` , `fg` , `fe` (open the picker again from there) , `gg` (fugitive) , `e` (oil) , `cd` or `m` (mark). See [doc/features/zoxide.md](doc/features/zoxide.md).
- **Marked paths**: `<leader>ff` and `<leader>fg` search every marked folder (just the cwd by default). Mark with `:Mark` (asks git root or file path in a repo) , from `<leader>fe` , or list and unmark with `:Marks`. Saved with the session.
- **Picker keys**: Neovim config files moved to `<leader>fn` (was `<leader>fe`) , notes moved to `<leader>fl` (was `<leader>fn`).
- **Fixes**: A hidden picker thrown away by opening another one left its paused `fd` stopped forever instead of killing it.

### v3.1
- **Telescope fully removed**: The LSP pickers (`gd` , `gr` , `gI` , `gt` , `<leader>fs` , `<leader>fS`) , breakpoints (`<leader>fb`) and sessions (`<leader>ss`) now use fzf-lua. Workspace symbols search live as you type.
- **Git keymaps**: `<leader>gc` runs `:Git commit` and `<leader>gp` runs `:Git push`. Preview hunk moved to `<leader>gh`.
- **Picker keys**: The zoxide picker is now `<leader>fz` (was `<leader>fp`). `<leader>fp` lists every fzf-lua picker (was `<leader>fs`) , so `<leader>fs` is only document symbols.
- **Sessions**: `<leader>sD` deletes all sessions after a yes / no picker. The `<leader>ss` picker shows a `<C-d>` delete hint under the results.
- **Molten keymaps**: `<localleader>ra` runs the cell and everything above it , `<localleader>rh` / `<localleader>rH` hide or show the cell's output / all outputs.
- **Fixes**: On Windows every file was treated as a symlink and reopened , breaking the window layout. Session save / delete no longer print deprecation warnings. Lockfile pins for the Linux-only plugins were restored.
- **Docs**: Feature docs moved to `doc/features` , with new pages for the Colemak layout and local settings.

### v3.0
- **Bootstrap installers**: One command sets up everything. `install/bootstrap.sh` supports Arch , Ubuntu/Debian and Rocky/RHEL , with or without sudo (system mode uses pacman , local mode puts pinned binaries in `~/.local/bin` , and builds nvim from source when glibc is too old). LaTeX and molten have their own scripts. Versions are pinned in `install/versions.env` , and a notes section at the end reports outdated tools and leftover copies.
- **Much better Windows support**: New `install/bootstrap.ps1` for PowerShell , no admin or MSYS2 needed (installs missing tools with scoop). `:terminal` uses MSYS2 bash when installed , treesitter parsers compile with gcc / clang / zig instead of looking for MSVC , and fuzzy finding works again. Rewrote the Windows guide. Molten and LaTeX stay Linux only.
- **Neovim 0.12 and treesitter main**: Moved from the archived treesitter `master` branch to `main`. tree-sitter and stylua are pinned in an nvim-only bin dir that always wins on nvim's PATH.
- **Telescope replaced by fzf-lua**: Faster finding with `fd` , zoxide + fd navigation with `<leader>fp` , command search with `<leader>fc`. Background searches pause when the picker is hidden instead of eating CPU.
- **Memory and process picker**: The status line shows how much memory nvim and its child processes use. `<leader>fm` lists them and can kill them.
- **Notebook improvements**: The nvim python venv is made with `uv`. Saving `.ipynb` no longer freezes nvim , kernels start in the background with a spinner , python cells in `.md` / `.qmd` are formatted with ruff , cell diagnostics clear properly , and images render again.
- **Local settings**: The keyboard layout now lives in a shared file (`~/.config/editor/layout`) that vim , bash and fish also read. `venv_path` can use variables like `$envdir` (warns instead of guessing when it's empty). LaTeX , molten and markdown images are toggled per machine.
- **Formatting**: Faster formatting with `prettierd` and `ruff` , `.qmd` files get formatted , and files without indent rules (ex. csv) no longer get mangled on save.
- **Terminals**: No terminal opens automatically on startup anymore. Terminal windows show relative line numbers , and the terminal header only takes the directory the shell sends (OSC 51).
- **Yanking and clipboard**: `:Yp` / `:Yf` yank the file path (and name) , `yp` does it for an oil entry , and `<leader>y` yanks with newlines removed (good for copying out of terminals). OSC 52 copying over SSH.
- **Status line**: Shows the git repo root consistently , terminal mode is orange , and the file path moved out of the global status line.
- **Smaller things**: Symlinks open their real file , lots of new LaTeX , CUDA and C++ snippets , stylua config moved to the dotfiles , and cursor centering no longer lags or skips lines.

### v2.0
- **Jupyter notebooks & code execution**: Major feature addition - execute code cells in `.ipynb` , `.md` , and `.qmd` files using Jupyter kernels via `molten.nvim` and `quarto.nvim`. Navigate cells with `]]`/`[[` , run with `<leader>rc`. Currently Linux-only.
- **Treesitter text objects**: Added custom text objects for markdown code cells - select with `ac`/`ic` , jump between cells , and navigate functions
- **Formatting system overhaul**: Unified formatting with LSP and Conform integration. Toggle per-buffer formatting with `<leader>tf`
- **Improved performance**: Replaced `vim.fn.system()` with `vim.system()` for Git operations , eliminating shell profile invocations and significantly reducing lag
- **CSV rendering**: Added `csvview.nvim` for readable CSV display with automatic view toggling
- **Documentation refactor**: Reorganized setup guides and added comprehensive notebooks documentation
- **Plugin cleanup**: Removed `mini.nvim` , fixed various keybinding conflicts , improved Oil.nvim integration
- **LaTeX snippets**: Expanded snippet collection with proof environments , math commands , and custom macros
- **Bug fixes**: Fixed autoformatting on new buffers , Clangd arguments , CSV navigation conflicts , and Stylua LSP false positives

### v1.3
- **Restructured plugin files**: Refactored all plugin code into files with accuarate naming. Created subdirectories under `lua/plugins/` for better organization.
- **Debug support**: Finally added debugging support with `nvim-dap` for C/C++ , Python , and Bash. This is a major feature I've been looking into.
- **Oil.nvim**: Now using `oil.nvim` for quick file creation and deletion.

### v1.2
- **LaTeX compilation support**: Added LaTeX support with automatic compilation and hot reloading using `vimtex` plugin
- **Git root caching**: Now caching Git root directory paths to reduce calls for `git -C %s rev-parse --show-toplevel` as this caused lag issues on Windows devices

### v1.1
- **Terminal title updates**: Resolved plugin loading order issue that prevented terminal titles from updating properly
- **Discord presence**: Added Discord presence using `presence.nvim`

### v1.0
- **Renamed to six.nvim**: Updated branding and reached version 1.0 milestone
- Cursor automatically centers when text changes (undo, edits, etc.) for better focus now
- Fixed EOF cursor positioning bug and improved save behavior with cursor centering
- **Added documentation**: Added Windows setup guide alongside existing Arch and Ubuntu documentation
