# colemak-dh layout

i code primarily using colemak-dh on ZSA's Moonlander keyboard (check out my [keyboard config](https://github.com/mrdandelion6/ViMak-Moonlander)) , and when i have to use a regular staggered keyboard i use qwerty. so the config can swap between the two layouts instantly.

## toggling

press `<leader>tk` or run `:ToggleKeyLayout`. it switches between qwerty and colemak-dh and prints which one is now on.

everything lives in [keymaps.lua](../../lua/core/keymaps.lua).

## what gets swapped

colemak-dh moves your movement keys from **hjkl to knei**. the keys those letters used to do get moved onto the letters hjkl freed up:

```bash
# pressing the left key (in []) triggers the action for key on the right
['k'] = 'h',
['n'] = 'j',
['e'] = 'k',
['i'] = 'l',

['K'] = 'H',
['N'] = 'J',
['E'] = 'K',
['I'] = 'L',

# notice, these are not symmetrical to above
['h'] = 'n',
['j'] = 'e',
['l'] = 'i',

['H'] = 'N',
['J'] = 'E',
['L'] = 'I',
```

so in practice:

| colemak key     | does                                                            | qwerty key      |
| --------------- | --------------------------------------------------------------- | --------------- |
| `k` `n` `e` `i` | left , down , up , right                                        | `h` `j` `k` `l` |
| `K` / `I`       | top / bottom of screen                                          | `H` / `L`       |
| `N`             | join lines                                                      | `J`             |
| `E`             | lsp hover                                                       | `K`             |
| `h` / `H`       | next / previous search result                                   | `n` / `N`       |
| `j` / `J`       | end of word / end of WORD                                       | `e` / `E`       |
| `l`             | insert mode (normal) , "inner" text objects (visual / operator) | `i`             |
| `L`             | insert at line start                                            | `I`             |

these are remaps , not just single keys , so they work inside key sequences too (`dn` deletes this line and the one below , `clw` changes inside a word , etc).

on top of the core keys:

- **window jumping** — `<C-k/n/e/i>` instead of `<C-h/j/k/l>`. `<C-l>` takes over `<C-i>` (jump forward)
- **treesitter text objects** — `lf` / `lc` (inside function / code cell) instead of `if` / `ic`
- **multicursor** (vim-visual-multi) — `<leader>vh` / `<leader>vn` / `<leader>ve` (select word / add cursor down / up) , `h` / `H` for next / previous match , `l` / `L` to insert

## how plugins follow the layout

whenever the layout changes , [keymaps.lua](../../lua/core/keymaps.lua) fires a `User KeyboardLayoutChanged` autocommand. plugins with their own layout-specific binds listen for it and rebind themselves (see [treesitter.lua](../../lua/plugins/language_support/treesitter.lua) and [multicursor.lua](../../lua/plugins/editor/multicursor.lua)). if you add a plugin with movement keys , do the same:

```lua
vim.api.nvim_create_autocmd('User', {
  pattern = 'KeyboardLayoutChanged',
  callback = function()
    local layout = vim.g.local_settings.keyboard_layout -- 'colemak' or 'qwerty'
    -- set your binds here
  end,
})
```

## remembering the layout

the current layout is saved to a plain text file containing just `colemak` or `qwerty` , by default `~/.config/editor/layout`. nvim reads it on startup , so it remembers which layout you were on. the file is shared on purpose , so other tools (vim , bash and fish in my [.dotfiles](https://github.com/mrdandelion6/.dotfiles)) can read the same file and use the same layout.

if the file doesn't exist yet , it's created with `qwerty`. to put it somewhere else , set `keyboard_layout_path` in `.localsettings.json` (see [local_settings.md](local_settings.md)).
