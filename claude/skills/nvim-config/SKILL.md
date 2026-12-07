---
name: nvim-config
description: Use whenever changing the user's Neovim config (six.nvim, at ~/.config/nvim on Linux and ~/AppData/Local/nvim on Windows) - adding or changing keymaps, pickers, plugins, plugin settings, options, lua/core modules, .localsettings.json fields, shell hooks or its docs. Covers where things go, the guidelines to follow, which docs to update with a change (CHANGELOG ...), formatting, testing in the running nvim, and applying the change live with scripts/apply.lua (it also presses Enter on the prompts a reload leaves) or telling the user to restart. Not for working with what's open in the editor (buffers, windows, showing the chat): that's the nvim skill.
---

# Changing the user's nvim config

The config is the repo `six.nvim`: `~/.config/nvim` on Linux, `~/AppData/Local/nvim` on
Windows. It's the same repo on both, so changes have to work on both unless they're
platform-bound (`require('core.platform').is_windows()` etc.).

## Before writing anything

- **Layout:** read `doc/files.md` for what each file and folder is for. In short: `init.lua`
  loads `lua/core/*` in order, then lazy.nvim loads one spec per file from `lua/plugins/<group>/`.
  Something about a specific plugin (its keymaps, commands, autocmds) goes in that plugin's
  file, not in `core/`.
- **Guidelines:** read the matching file in `doc/guidelines/` before building something it
  covers, and follow it. `fzf-lua.md` is for any picker (user, 2026-12-07). If you build a
  new kind of thing that will come up again, offer to add a guideline for it.
- **Copy what's there:** find the closest existing feature and match how it's done (look,
  keys, comments, naming) instead of inventing a new way.
- **Machine-specific values** go in `.localsettings.json` (gitignored). A new field also goes
  in `.localsettings_template.json` and `doc/features/local_settings.md`, and the code needs
  a default for when the field is missing, since existing local files won't have it.
- **Keymaps:** check the key is free first (`rg` the config, and `vim.api.nvim_get_keymap` /
  buffer-local maps from plugins like gitsigns). If it's taken, ask the user before moving
  anything.

## Writing it

- Existing files: match their style and line endings. On Windows most files are CRLF, and
  some tools (`sed -i`, `perl -pi`) strip the `\r`. Check after (`rg -c $'[^\r]$' <file>`
  should find nothing) and put them back if they're gone.
- Lua style is the user's stylua config, `~/.config/stylua/.stylua.toml`. Check only the
  files you touched: `stylua --config-path ~/.config/stylua/.stylua.toml --check <file>`
  (Windows: stylua is `~/AppData/Local/nvim-data/mason/packages/stylua/stylua.exe`. Run it on
  a CR-stripped copy, or it reports the whole file). Don't reformat lines you didn't change.
- Comments look like the rest of the config: lowercase, ` , ` before commas, saying why.

## Docs to update in the same change

- `CHANGELOG.md`: a bullet under the newest version at the top, sized to how big the
  change is (user, 2026-12-07). The details go in the docs, not here.
  - Small tweaks, fixes, and changes to the claude skills or docs: no entry.
  - A small feature or a changed key: one short sentence (ex. `<leader>gl` got one line).
  - A bigger feature or a change to how things work: two sentences at most (ex. the link
    scripts).
  - Only a very big feature gets a longer explanation.
- `doc/files.md`: a row for a new file in `lua/core/` (or wherever the table covers).
- `doc/features/*.md`: when the feature has a page (`local_settings.md` for settings fields,
  `claude.md`, `zoxide.md` ...).
- `doc/guidelines/*.md`: when the change sets or changes a pattern other code should follow.
- `README.md`'s "latest changes" only for big features, and ask first.

## Test, then apply it live

The user wants every change applied to the nvim they're running, so they see it without a
restart. Do it after the change is tested, every time it's possible (user, 2026-12-07).

1. **Test in the running nvim** with the `nvim` skill's `nvim-lua` helper. Call the new code
   without taking the user's focus: ex. swap `fzf.files` for a function that records its
   opts, run the keymap's callback (`vim.fn.maparg('<Space>ff', 'n', false, true).callback()`),
   put the real function back and check what was recorded. Don't open windows or pickers
   yourself.
2. **Apply it** with the script. It runs nvim headless and talks to `$NVIM` over rpc:

   ```bash
   timeout 60 nvim --headless -l ~/.claude/skills/nvim-config/scripts/apply.lua core git_checks
   timeout 60 nvim --headless -l ~/.claude/skills/nvim-config/scripts/apply.lua plugin fzf-lua
   timeout 60 nvim --headless -l ~/.claude/skills/nvim-config/scripts/apply.lua unstick
   ```

   - `core <module>` reloads `lua/core/<module>.lua` (clears `package.loaded`, requires it
     again, and runs its `.setup()` if `init.lua` calls that).
   - `plugin <name>` re-runs a plugin's spec and `config` (lazy's reload). The name is the
     repo name in the spec, ex. `fzf-lua`, `vim-fugitive`, `gitsigns.nvim`.
   - `unstick` presses Enter on a waiting "Press ENTER" prompt. A reload that prints
     something leaves one, and the script presses those itself. It checks the mode first and
     only presses when it really is a prompt (user, 2026-12-07).
   - It prints what the reload printed and exits 1 if the reload raised an error.
3. **Check it took, where the user sees it**: ex. the new keymap is there (`maparg`), the new
   function returns what it should. lazy's own "Config Change Detected" only re-reads specs
   and doesn't run `config` again, so don't count on it.
   - Check the code that puts it on screen, not only the module you changed. Other plugins
     often keep their own copy or cache. Ex. a devicons override: `devicons.get_icon` had the
     new icon, but fzf-lua kept its own icon table from startup and oil only fetches icons
     when it redraws, so the user saw nothing (user, 2026-12-07). Find every consumer
     (`rg` the plugin dirs in `~/.local/share/nvim/lazy`) and query each one the way it
     looks the thing up.
   - Refresh or rebuild those caches live when you can, through the plugin's own load or
     refresh function, and check that the result isn't empty for other inputs too.
   - Anything already drawn (open oil / picker buffers, the statusline) keeps the old
     look until it redraws. Redraw it if you can do that without taking focus. If you can't,
     tell the user exactly what to do (ex. `:e` in the oil buffer).
   - Only say it's live once every place the user would look shows it. If you couldn't
     check one, say which one and that you didn't check it. Don't call the whole change
     live.

Never run `:Lazy reload` or anything else that can print through `nvim-lua` directly. It
leaves nvim stuck on a prompt and the rpc call hangs. If nvim stops answering, run
`apply.lua unstick`.

### Say which it is, last

End every config change's final message with one short line on its own: either that
it's already live in their running nvim, or that they need to restart nvim (and why). Not
buried in a paragraph (user, 2026-12-07). "Live" means you checked it in every place the
user will see it (step 3), not only that the reload worked. If something still needs the
user to redraw or reopen it, say that in the same line.

### When it can't be applied live

Tell the user at the end, plainly, that they need to quit and reopen nvim, and why
(user, 2026-12-07). The usual cases:

- `init.lua` changes (load order, leader, PATH setup) and `lua/core/lazy.lua`.
- A new plugin, a removed plugin, or a changed `lazy-lock.json`.
- Things a plugin only does once at startup that its `config` can't redo (some `setup()`
  calls break when run twice, `event = 'VimEnter'` work ...).
- Something removed: a deleted keymap, option or autocmd stays in the running nvim until a
  restart, unless you also undo it live (ex. `vim.keymap.del`).
- No `$NVIM` (Claude isn't running inside the user's nvim).

## Other repos

- Files linked out of this repo (shell hooks, the claude skills) are listed in their
  folder's `link.lua` (`shell/link.lua`, `claude/link.lua`). `lua/core/links.lua` does the
  linking for nvim's startup, the bootstrap scripts and manual runs (`nvim -l <folder>/link.lua`).
  A new linked file needs an entry in its folder's `link.lua`, with `needs` set to the
  program's own folder when the link only makes sense if that program is set up. A new
  folder with links also goes in the `folders` list in `links.lua` and in both bootstrap
  scripts. For a new folder under `~/.claude`, add it to `~/.claude/.gitignore` too, since
  it's tracked here. After changing one, run its `link.lua` to make the link right away.
- Committing: only when asked, with the `git` skill.
