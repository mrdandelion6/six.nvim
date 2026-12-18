---
name: nvim
description: Use whenever you (Claude Code, Antigravity or another agent) are running inside the user's Neovim (the NVIM environment variable is set, or the system prompt says you are in a Neovim terminal buffer) and the task touches their editor - what's open or on screen, their buffers, windows, splits, cursor, selection or diagnostics, opening or showing a file, editing a buffer that has unsaved changes, running an Ex command or Lua in their nvim, or showing them this chat ("put our chat in buffer 5", "open it on the right").
---

# Controlling the user's Neovim

You're running in a terminal buffer inside the Neovim the user is working in right now. `$NVIM` is that nvim's server address, so you can run any Lua in it, which covers everything a keymap or command could do.

## Running Lua in their nvim

Use the helper in this skill's folder. It sends the code to `$NVIM`, runs it, and prints whatever it returns (strings as they are, anything else through `vim.inspect`):

```bash
bash ~/.ai/skills/nvim/scripts/nvim-lua 'return vim.api.nvim_get_current_buf()'

bash ~/.ai/skills/nvim/scripts/nvim-lua <<'EOF'
local out = {}
for _, w in ipairs(vim.api.nvim_list_wins()) do
  local b = vim.api.nvim_win_get_buf(w)
  table.insert(out, { win = w, buf = b, name = vim.api.nvim_buf_get_name(b), modified = vim.bo[b].modified })
end
return { current_win = vim.api.nvim_get_current_win(), wins = out }
EOF
```

- `agent_buf` is already defined in the code: it's your own terminal buffer, the one showing this chat. It's nil only if you aren't in a terminal buffer of this nvim.
- Exit code 1 means the Lua raised an error (printed on stderr, with line numbers that match your code). Exit code 2 means you aren't inside nvim, or nvim didn't answer within 10 seconds.
- Multi-line code goes through a heredoc with a quoted `'EOF'`, so the shell leaves `$` and quotes alone.
- Return plain data (strings, numbers, tables). Ex command output comes back with `vim.api.nvim_exec2(cmd, { output = true }).output`.

## Rules

- **Stuck on a prompt:** if `nvim-lua` says nvim didn't answer, it's usually waiting on a "Press ENTER" prompt. `timeout 60 nvim --headless -l ~/.ai/skills/nvim-config/scripts/apply.lua unstick` presses Enter only if that's what it is. Don't send keys blind.
- **Don't take the user's focus.** They're working in another window while you run. Don't change the current window, mode or cursor unless they ask. To act on another window, pass its id to `nvim_win_set_buf` and similar functions, or wrap the change in `vim.api.nvim_win_call(win, fn)`.
- **Nothing that waits for input.** `vim.fn.input`, `confirm`, `:s///c`, `:!cmd` and a long message's "Press ENTER" prompt all block nvim, and your call with it. Use `vim.notify` to tell the user something.
- **Editing files:** if a file's buffer has no unsaved changes (`vim.bo[b].modified == false`), edit the file on disk with your normal tools. Their config reloads changed files on its own (`:checktime`). If the buffer has unsaved changes, editing the file on disk would conflict with them, so change the buffer with `vim.api.nvim_buf_set_lines` or `nvim_buf_set_text` instead, and don't save it unless they ask.
- Don't close their windows or delete their buffers unless asked.
- Buffer numbers and window ids are different things. When the user says "buffer 5", find the window that shows buffer 5 (`vim.fn.win_findbuf(5)`). If no window shows it, use the current window.

## Common requests

Show this chat in place of buffer `n` (or in a given window):

```lua
local win = vim.fn.win_findbuf(n)[1] or vim.api.nvim_get_current_win()
vim.api.nvim_win_set_buf(win, agent_buf)
```

Open this chat in a split on the right, without moving the user's cursor:

```lua
vim.api.nvim_open_win(agent_buf, false, { split = 'right', win = 0 })
```

Open a file at a line in a window, without moving the user's cursor:

```lua
vim.api.nvim_win_call(win, function()
  vim.cmd('edit +' .. line .. ' ' .. vim.fn.fnameescape(path))
end)
```

Read a buffer, including unsaved changes: `table.concat(vim.api.nvim_buf_get_lines(b, 0, -1, false), '\n')`.

The user's last visual selection in a buffer: `vim.api.nvim_buf_get_mark(b, '<')` and `vim.api.nvim_buf_get_mark(b, '>')` (row is 1-based, column is 0-based).

Diagnostics: `vim.diagnostic.get(b)`, where each item has `lnum`, `col`, `severity` and `message`.

Their keymaps and commands, to check what a key does or run one of their commands: `vim.api.nvim_get_keymap('n')` and `vim.api.nvim_get_commands {}`.
