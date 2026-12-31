# config files

a quick overview of what each file in the config is for.

```
init.lua
lua/
├── core/        editor setup that isn't tied to a plugin
├── plugins/     one lazy.nvim spec per file , grouped by category
├── snippets/    custom luasnip snippets
├── to_try/      leftovers from kickstart.nvim i haven't tried yet
└── local/       your own plugins , gitignored (optional)
after/queries/   extra treesitter queries
install/         bootstrap scripts
shell/           shell hooks for terminals inside nvim
doc/             these docs
```

## init.lua

the entry point. sets the leader key , puts the pinned tools from `install/` first on nvim's PATH , loads every `core/` module in order , then hands the `plugins/` folders to lazy.nvim.

## lua/core/

editor setup that isn't tied to any plugin. if something is about a specific plugin (its keymaps , commands or autocommands) , it lives in that plugin's file under `plugins/` instead.

| file                 | what it's for                                                                                                                                                                                                                                                 |
| -------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `options.lua`        | plain vim options (line numbers , tabs , search , splits , scrolloff ...) and turns netrw off                                                                                                                                                                 |
| `clipboard.lua`      | syncs the system clipboard , using osc 52 over ssh                                                                                                                                                                                                            |
| `local_settings.lua` | loads `.localsettings.json` and the keyboard layout file. see [local_settings.md](features/local_settings.md)                                                                                                                                                 |
| `keymaps.lua`        | general keymaps and the colemak-dh / qwerty toggle. see [colemak_layout.md](features/colemak_layout.md)                                                                                                                                                       |
| `cmds.lua`           | general user commands (`:Vr` / `:Hr` resize , `:Vst` terminal split , `:Yp` / `:Yf` yank paths) and autocommands (yank highlight , reload changed files , terminal settings ...)                                                                              |
| `cursor.lua`         | keeps the cursor centered , even at the end of a file                                                                                                                                                                                                         |
| `format.lua`         | everything about formatting: `:Format` , format on save and its toggles , `:W` to save without formatting                                                                                                                                                     |
| `filetype.lua`       | extra file extensions (`.qmd` , `.cu` , `.hip` ...)                                                                                                                                                                                                           |
| `platform.lua`       | os detection and cross-platform helpers. on windows it also picks the shell (msys2 bash or powershell) and a c compiler for treesitter                                                                                                                        |
| `lazy.lua`           | installs lazy.nvim if it's missing                                                                                                                                                                                                                            |
| `icons.lua`          | fallback icons for the lazy ui when there's no nerd font                                                                                                                                                                                                      |
| `theme/`             | light / dark mode: `switch.lua` switches catppuccin and the palette and reapplies highlights after a switch (`:Theme`) , `dark.lua` / `light.lua` are the two palettes. see [light_mode.md](features/light_mode.md)                                           |
| `links.lua`          | links files from this repo into other programs' folders on startup (ex. the nvim skill). never replaces what's there , warns instead.   see [suppress_link_warnings](features/local_settings.md#suppress_link_warnings)                                       |
| `agents/`            | agent chats (claude , agy) in terminal buffers: `init.lua` starts / resumes / restarts them and has the `<leader>fc` picker , `clis.lua` has one entry per CLI , `dictate.lua` is `<leader>cd` voice dictation. skipped with no CLI installed. see [agents.md](features/agents.md) |
| `terminals.lua`      | `<leader>ft` picks an open terminal buffer (not agent chats , those are `<leader>fc`) by bufnr , cwd and what runs in it , most recently used first , the current one last. `<C-d>` deletes it. `:TermName <name>` names the current terminal. also tracks ssh sessions for the winbar's `[user@host]`                                        |
| `git_checks.lua`     | `<leader>gl` lists the repos in `common_git_checks` (`<leader>gt` the ones in `common_tool_checks`) with their state (`[clean]` , `[dirty]` , `↑n` not pushed ...) after fetching them. `<CR>` opens fugitive. see [common_git_checks](features/local_settings.md#common_git_checks)                          |
| `utils.lua`          | shared helpers: git root , memory usage and the process list for `<leader>fm` , copying messages                                                                                                                                                              |
| `marked_paths.lua`   | the folders `<leader>ff` / `<leader>fg` search (just the cwd by default). changed with `:Mark` , `:Marks` and `<leader>fe` , saved with the session. see [zoxide.md](features/zoxide.md)                                                                      |

## lua/plugins/

every file returns a [lazy.nvim spec](https://lazy.folke.io/spec) , and `init.lua` imports each folder as a whole. so to add a plugin , drop a new file in the folder that fits. there's no list to update.

| folder              | what's in it                                                       |
| ------------------- | ------------------------------------------------------------------ |
| `editor/`           | editing helpers: commenting , multicursor , todo comments ...      |
| `language_support/` | lsp , treesitter , completion , formatting (conform) , latex , csv |
| `nav/`              | finding and moving around files: fzf-lua and oil                   |
| `ui/`               | colorscheme , status line , which-key , notifications , file icons |
| `workflow/`         | git , debugging (dap) , sessions                                   |
| `notebooks/`        | molten , quarto and image rendering. only loaded on linux          |
| `integrations/`     | outside services , like discord presence                           |

some things to know when changing them:

- **plugins follow the keyboard layout.** plugins with movement keys rebind themselves on the `User KeyboardLayoutChanged` event. if you add one , see [colemak_layout.md](features/colemak_layout.md#how-plugins-follow-the-layout)
- **some plugins can be switched off per machine.** molten , vimtex and inline markdown images only load when turned on in `.localsettings.json`
- **versions are pinned** in `lazy-lock.json`. `:Lazy update` updates them and the lockfile. restart nvim afterwards , because a plugin updated while nvim is running can throw errors until you do

## lua/snippets/

custom [luasnip](https://github.com/L3MON4D3/LuaSnip) snippets , one file per filetype (`cpp.lua` , `tex.lua` , `ipynb.lua`). they don't load on their own: each one is registered in [autocomplete.lua](../lua/plugins/language_support/autocomplete.lua) , so a new file needs a line there too.

## lua/to_try/

plugin configs from the original **kickstart.nvim** (autopairs , indent lines , linting) that i haven't tried yet. nothing here is loaded.

## lua/local/

not in the repo. if this folder exists , `init.lua` imports it like the `plugins/` folders. use it for plugins you only want on one machine.

## after/queries/

extra treesitter queries. `markdown/textobjects.scm` defines code cells as text objects , used for notebooks.

## install/

the bootstrap scripts that install nvim and everything it needs , plus optional setup for molten and latex. see [install/README.md](../install/README.md).

## shell/

shell pieces for terminals inside nvim. outside nvim they do nothing. [link.lua](../shell/link.lua) lists where each one goes , and [links.lua](../lua/core/links.lua) links them into place on startup. the bootstrap scripts run it too , and so can you: `nvim -l ~/.config/nvim/shell/link.lua`. without fish installed the fish hook is left out. a shell that isn't set up (no `~/.config/fish` , no `~/.config/shell`) is skipped with a warning. `ai/link.lua` does the same for the agent skills and `bin/nvim_agent`.

| file              | linked to                         | what it's for                                                                                                                                                                     |
| ----------------- | --------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `bin/notify_nvim` | `~/.local/bin/notify_nvim`        | tells nvim the terminal's directory , so the statusline shows it , and when an ssh session starts and ends                                                                                                                  |
| `bin/nvim_agent`  | `~/.local/bin/nvim_agent`         | `claude` / `agy` wrapper: tells nvim when they start and quit , and gives claude the nvim skill's prompt. only linked with one installed. see [agents.md](features/agents.md)      |
| `nvim.bash`       | `~/.config/shell/nvim.bash`       | calls `notify_nvim` when the directory changes and around `ssh` , and aliases `claude` / `agy` to `nvim_agent`. add `[ -f ~/.config/shell/nvim.bash ] && . ~/.config/shell/nvim.bash` to your `~/.bashrc` |
| `nvim.fish`       | `~/.config/fish/conf.d/nvim.fish` | the same for fish , which loads `conf.d` by itself                                                                                                                                |

## ai/

the nvim side of the shared agent setup in `~/.ai` (read by claude code and antigravity). [link.lua](../ai/link.lua) links the skills into `~/.ai/skills` on startup , same as `shell/link.lua`. see [agents.md](features/agents.md).

| file                  | what it's for                                                                                                    |
| --------------------- | ---------------------------------------------------------------------------------------------------------------- |
| `skills/nvim/`        | the `nvim` skill: how an agent in a terminal buffer drives this nvim (`scripts/nvim-lua`) , and its system prompt |
| `skills/nvim-config/` | the `nvim-config` skill: how to change this config , and `scripts/apply.lua` to reload a change live             |
| `bin/nvim_dictate.py` | the `<leader>cd` voice dictation helper (`pw-record` and `whisperctl transcribe`)                                |
