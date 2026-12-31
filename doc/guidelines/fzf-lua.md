# fzf-lua pickers

how new pickers should look and act , so they all feel like the same thing. there's two kinds: a single list with no preview , and two panes (list + preview) like `<leader>ff` / `<leader>fg`. pick whichever fits and copy the setup below , don't invent a new look.

## single list (no preview)

for picking one thing out of a short list: open terminals (`<leader>ft`) , agent chats (`<leader>fc`) , sessions (`<leader>ss`) , marked paths (`:Marks`) , git repos (`<leader>gl`). copy one of those , they all use this:

```lua
require('fzf-lua').fzf_exec(function(cb)
  for _, row in ipairs(rows()) do
    cb(row)
  end
  cb()
end, {
  prompt = '> ',
  winopts = { title = ' Terminals ', height = 0.4, width = 0.6 },
  previewer = false,
  headers = false,
  fzf_opts = {
    ['--no-sort'] = true,
    ['--header'] = '\n<C-d> delete buffer',
  },
  fzf_colors = { ['header'] = { 'fg', 'Comment' } },
  actions = {
    ['default'] = function(selected) ... end,
    ['ctrl-d'] = { fn = function(selected) ... end, reload = true },
  },
})
```

the rules:

- **size**: `height = 0.4` , `width = 0.6`. go wider (ex. `0.7`) only if the rows really need it.
- **title**: one or two words with a space on each side , `' Git Repos '`. the prompt is always just `'> '`.
- **the key hint**: every extra key goes in fzf's `--header` , grayed out with `Comment` , with a blank line above it (the `\n` at the start). `headers = false` turns off fzf-lua's own actions header so ours is the only one. `<Enter>` doesn't need a hint , it's obvious. several keys go on one line with two spaces between: `'\n<C-d> unmark / mark  <Enter> actions'`.
- **order**: `--no-sort` so the list stays in the order we made it (most recent first , the config order ...). fzf still filters as you type.
- **the current item**: when the list has the thing you're already on (the current terminal , chat ...) , put it last and gray it out , so `<Enter>` right away swaps to the previous one. for terminal buffers use `origin()` and `sort()` from `core/terminals.lua`. get the current buffer before opening the picker , the rows are built with fzf's window focused.
- **keys**: `<C-d>` deletes / removes the item , `<C-r>` checks or loads everything again. anything that changes the list gets `reload = true` so it shows the new list right away instead of closing. a refresh with nothing to do is just `{ fn = function() end, reload = true }`.
- **contents**: pass a function , not a table , so `reload` builds the rows again. `cb()` with no argument ends the list. `cb` can also be called later from a `vim.system` callback (wrapped in `vim.schedule`) , fzf shows its spinner until then. `<leader>gl` does this to fetch every repo first.
- **columns**: pad each column to the widest one with `vim.fn.strdisplaywidth` (not `#` , icons and arrows are more than one byte) and put two spaces between columns.
- **colors**: optional. use `require('fzf-lua').utils.ansi_codes` (`green` , `yellow` , `red` , `magenta` , `grey` ...) and pad on the plain text , before coloring. grey is good for less important stuff like paths.
- **finding the picked item**: don't parse the row back into data. keep a table from row text to the item while building the rows , and look the selected row up in it. strip color codes and padding first (`vim.trim` , `gsub('\27%[[%d;]*m', '')`) since fzf can give it back either way.
- **empty list**: if there's nothing to pick , `vim.notify` it (ex. `'No terminals open'`) and don't open the picker at all.

## two panes (list + preview)

for when you need to see inside each item before picking: files , grep , `<leader>fm`. these don't set any size or layout , they take it all from the global `fzf.setup` in [fuzzy.lua](../../lua/plugins/nav/fuzzy.lua):

- `width = 0.8` , `height = 0.9`
- the preview is `layout = 'flex'`: on the right taking half (`right:50%`) , or on top taking 45% (`up:45%`) once the window is under 120 columns
- `<C-d>` / `<C-u>` scroll the preview , `<C-q>` sends everything to the quickfix list
- the Telescope highlight groups for colors , so it looks like the old telescope setup

so the rules:

- **use a builtin if one fits** (`fzf.files` , `fzf.live_grep` , `fzf.blines` ...) and only pass what's different: `cwd` , `cmd` , a `prompt` or a `title`. ex. `fzf.files { cwd = vim.fn.stdpath 'config', prompt = 'Find Files in Neovim Config> ' }`.
- **don't touch** `winopts` size , `preview` layout , colors or the keymaps. if every picker needs a change , change it once in `fzf.setup`.
- **custom list** with a preview: `fzf_exec` with a `preview = function(items) ... end` that returns the lines to show (see `<leader>fm`). the prompt says what you're searching , `'Memory> '` , and the title can carry extra info , `' Memory: 12.3G total '`.
- **key hint**: same as the single list , `'\n<Enter> stop/kill'` in `--header`. since `<C-d>` scrolls the preview here , pick another key for deleting.
- **gitignored files**: a picker over files in a folder should hide gitignored files when the folder is in a git repo , with `<C-g>` to show them , like `<leader>ff` / `<leader>fg`. open them with `find_files` / `grep_files` in fuzzy.lua instead of `fzf.files` / `fzf.live_grep` , they add the hint and the toggle only inside a repo. `<C-g>` is taken for this , so in grep pickers the live grep / fuzzy switch is `<C-f>`.
- **`<Esc>` closes** the picker straight away , `on_create` sets that up for every fzf-lua window. don't map `<Esc>` again in a picker.
