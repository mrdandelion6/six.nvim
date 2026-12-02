# zoxide picker

`<leader>fe` jumps anywhere with [zoxide](https://github.com/ajeetdsouza/zoxide) , then does something there: find files , grep , open oil or fugitive , change the cwd , or open the picker again from that folder. it also sets up **marked paths** , the folders `<leader>ff` and `<leader>fg` search.

the code is in [fuzzy.lua](../../lua/plugins/nav/fuzzy.lua) (the `ZOXIDE + FD PICKER` and `:Mark AND :Marks` sections) and [marked_paths.lua](../../lua/core/marked_paths.lua).

## the picker

```
╭──────────── Zoxide ────────────┬──── ~/code  <Tab> cycle ────╮
│      2.5    ~/code/projects    │  configs                    │
│      8.0    ~/code             │  projects                   │
│ ▌     cd    ~/code/scripts     │  scripts                    │
│    score    folder             │  tools                      │
│ > scripts                      │  configs/ViMak-Moonlander   │
╰────────────────────────────────┴─────────────────────────────╯
```

### left pane: zoxide

the same list as `:FzfLua zoxide` , with each folder's score , but filtered by zoxide itself instead of fzf. so every row is a folder `e <query>` (my shell's zoxide command) could take you to , best match at the bottom.

the **bottom row** , where `<Enter>` goes , is always where `e <query>` in a terminal would go:

1. if the query is a folder , that folder. it can be absolute (`/mnt/hdd2`) , start with `~` (`~/code`) or be relative to the picker's root (`src/lua` , `../docs`). it shows `cd` as its score.
2. otherwise , zoxide's best match for the words in the query (frequency and recency).
3. no match at all: the list is empty and the query turns **bold red**.

with an empty query you get the whole zoxide list (a bare `e` just goes home , so there's nothing to pin).

the folder you're in is left out of the list , same as `e` does.

### right pane: folders under the root

every folder under the picker's root , found with `fd` , fuzzy filtered by the query. the root is the cwd , or the folder you chained from (see below). to keep it fast it only goes 4 levels deep and doesn't cross into other drives or mounts (`--max-depth 4 --one-file-system`) , so it's fine to open even from `/`. it skips the same folders `<leader>ff` does (`.git` , `node_modules` , `build` , `lib` , ...).

### tab-cycling

`<Tab>` puts the next folder from the right pane into the query , `<S-Tab>` the previous one. since the query is now a folder relative to the root , the bottom row on the left jumps to it.

while you cycle , the right pane stays as it was , with `>` on the folder you're on. type anything and cycling ends: the right pane filters again with the new query.

so a quick way to get somewhere near the root: type a few letters , `<Tab>` until the right folder is in the query , `<Enter>`.

## what you can do with a folder

`<Enter>` opens a small box. type the keys of what you want , like a keymap:

| keys | does                                               |
| ---- | -------------------------------------------------- |
| `ff` | find files in it                                   |
| `fg` | grep in it                                         |
| `fe` | open the zoxide picker again , rooted there        |
| `gg` | fugitive status for its git repo                   |
| `e`  | open it in oil                                     |
| `cd` | make it the cwd                                    |
| `m`  | mark / unmark it for `<leader>ff` and `<leader>fg` |

`<BS>` deletes a key , `<Esc>` , `<Enter>` or `q` cancel. keys that don't lead to anything are ignored.

everything except `m` counts as going there , so zoxide raises its score just like `e` would.

### chaining

`fe` opens the picker again with the picked folder as the root , so the right pane now lists folders under it. keep going until you're where you want , then finish with `ff` , `fg` , `e` ...

```
<leader>fe   type "code" , <Enter> , fe     -> picker rooted at ~/code
             type "proj" , <Tab> , <Enter>  -> ~/code/projects
             ff                             -> find files in there
```

### cd

`cd` runs `:cd` and also moves `start_dir` (where nvim was launched) , which is what `<leader>ff` and `<leader>fg` search. so after a `cd` they search the new folder.

auto-session saves on exit for the cwd nvim has then. it only saves if that folder already has a session , so after a `cd` the session you started in won't be updated.

## marked paths

`<leader>ff` and `<leader>fg` search every marked folder. by default that's just the cwd , so they work exactly like a normal file / grep search until you mark something else.

- the cwd is a special entry: it follows the cwd when that changes (the `cd` action). it can be unmarked too.
- a marked folder inside another marked folder isn't searched twice.
- folders that don't exist anymore are skipped.
- with more than one folder , the picker title says how many (`Files in 3 marked paths`). files from the cwd show as `./file` , the rest relative to the cwd or as full paths.
- if nothing is marked at all , they search the cwd and tell you so.

marked paths are saved with the session , so they come back when auto-session restores it. a new nvim without a session starts with just the cwd.

### :Mark

marks the current buffer's folder , or unmarks it if it's already marked. "folder" means: a file's folder , oil's folder , a terminal's start folder , or the cwd for anything else.

in a git repo it asks first:

```
1  mark git root  ~/.config/nvim
2  mark file path  ~/.config/nvim/lua/core
```

### :Marks

lists the marked folders. the cwd is always listed , with `(cwd)` or `(cwd , not marked)` after it.

- `<C-d>` unmarks the folder (or marks the cwd again).
- `<Enter>` opens the same box as `<leader>fe` for that folder.

you can also mark from `<leader>fe` with `m`.

## background searches

the `fd` that fills the right pane runs in the background. it acts like the other pickers' searches:

- hide the picker (`<Esc>`) and it's paused. `<leader>fa` resumes the picker and the search.
- open another picker or quit nvim and it's killed.
- on windows there's no pausing , so hiding kills it and resuming starts it again.

## how it works

for anyone changing it:

- fzf runs with its own search disabled (`--disabled`). on every keystroke , fzf calls back into nvim (fzf-lua's rpc) , which asks zoxide for the rows and sends them back.
- the right pane is fzf-lua's preview window , drawn from lua with a custom previewer. it doesn't follow the focused row. it's redrawn when the folder list changes.
- the red query: fzf colors the query with its `disabled` color while search is off. with no rows the picker turns search on (there's nothing for it to filter) , so fzf uses the `query` color , which is set to bold red.
