# local settings

settings that differ between machines live in `.localsettings.json` in the root of the config. it's gitignored , so nothing in it gets pushed to the repo.

the first time you run `nvim` , it's generated from [.localsettings_template.json](../../.localsettings_template.json). after that it's yours to edit. the file is read once on startup ([local_settings.lua](../../lua/core/local_settings.lua)) , so restart nvim after changing it.

```json
{
    "exclude_autoformat": ["ViMak%-Moonlander/src/keymap%.c$"],
    "venv_path": "$envdir",
    "notes_path": "~/code/projects/learn-to-code",
    "custom_clang_format": false,
    "molten_support": false,
    "latex_support": false,
    "render_markdown_images": false,
    "keyboard_layout_path": "~/.config/editor/layout",
    "suppress_link_warnings": {},
    "common_git_checks": ["~/.claude", "~/.dotfiles", { "path": "~/.winfiles", "os": "windows" }],
    "common_tool_checks": ["~/code/tools/*"]
}
```

## fields

### venv_path

the folder that holds the python venvs. nvim's own venv is `<venv_path>/neovim` , and only molten uses it. it can use environment variables (`$VAR` / `${VAR}`) and a leading `~`. required on linux , ignored on windows.

see the [install readme](../../install/README.md#venv_path) for the full rules.

### keyboard_layout_path

the file that stores whether you're on `colemak` or `qwerty`. defaults to `~/.config/editor/layout` when missing or empty. see [colemak_layout.md](colemak_layout.md).

### notes_path

a folder of notes you want to search often. `<leader>fl` opens a fuzzy finder over it. i point it at my [learn-to-code](https://github.com/mrdandelion6/learn-to-code) notes repo , feel free to clone it and use it too.

### common_git_checks

the repos `<leader>gl` lists , each with the state of the whole repo in front:

- what the work tree is: `[clean]` , `[dirty]` (changes not staged or untracked files) , `[staged]` (only staged changes) , `[conflict]` , or what git is in the middle of (`[merging]` , `[rebasing]` , `[cherry-picking]` , `[reverting]` , `[bisecting]`)
- then `↑n` for commits not pushed and `↓n` for commits not pulled , or `no upstream` / `detached`

the rows are grouped by state: clean repos at the top , then clean ones with `↑` / `↓` (or no upstream) , staged , dirty , and conflicts or a merge / rebase at the bottom by the prompt , where the cursor starts. typing filters without reordering them.

every repo is fetched first (in parallel , up to 15s each) , so `↑` / `↓` are up to date. a fetch that fails (no network) says `fetch failed` and shows what's known locally. `<CR>` opens the repo's fugitive status (`:G`) , `<C-r>` checks them all again.

an entry is a path (`~` and `$VAR` work) , or `{ "path": ... , "os": "windows" }` to list it on one os only (`windows` , `linux` or `mac`). this config's own repo and `notes_path` are always listed first. a path that doesn't exist or isn't a git repo is left out without a warning. without the field , the defaults above are used.

### common_tool_checks

the same picker for the tools you use , on `<leader>gt` (titled "Git Tools"). entries work like `common_git_checks` , and one ending in `/*` (ex. `"~/code/tools/*"`) lists every git repo right inside that folder , so a tool cloned there shows up on its own. this config and `notes_path` aren't added here. without the field the list is empty.

### exclude_autoformat

a list of lua patterns. files whose path matches one aren't formatted on save. note these are [lua patterns](https://www.lua.org/manual/5.1/manual.html#5.4.1) , not globs or regex , so escape `-` and `.` with `%`.

### custom_clang_format

when `true` , c / c++ files are formatted with your own `.clang-format` file instead of the config's built-in style. see [conform.lua](../../lua/plugins/language_support/conform.lua).

### molten_support

when `true` , loads molten for running code cells in notebooks. also needs a valid `venv_path`. linux only. see [notebooks.md](notebooks.md).

### latex_support

when `true` , loads vimtex for writing and compiling latex. linux only. see [latex.md](latex.md).

### render_markdown_images

when `true` , images in markdown / quarto files are rendered inline (image.nvim , needs a terminal that supports the kitty graphics protocol , like wezterm or kitty). molten's cell output images show either way.

### shell

not in the template. set it to override the shell `:terminal` uses , for example `"shell": "fish"`.

### suppress_link_warnings

on startup nvim links some files from this repo into other programs' folders ([links.lua](../../lua/core/links.lua)) , ex. the nvim skill into `~/.ai/skills/nvim`. each folder lists its own links in its `link.lua` (`shell/` , `ai/`) , which you can also run by hand: `nvim -l ~/.config/nvim/shell/link.lua`. if something else is already there , or the program's folder doesn't exist (ex. no `~/.config/fish` without fish) , it's left alone and you get a warning. `:SuppressLinkWarning <group>/<id>` (the warning names it) hides that warning for good by adding it here , grouped by what the link is for. `"*"` in a group's list hides all of that group's warnings.

```json
"suppress_link_warnings": {
    "ai": ["skills/nvim"]
}
```
