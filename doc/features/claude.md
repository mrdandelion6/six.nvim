# claude code

claude code instances in terminal buffers , that know they're inside this nvim and can drive it. the code is in [claude.lua](../../lua/core/claude.lua) , the skill in [claude/skills/nvim](../../claude/skills/nvim/SKILL.md).

everything is skipped when the `claude` executable isn't installed: no keymaps , no `<leader>fe` entries , no skill link.

## keymaps

| keys                              | what it does                                                                                                                     |
| --------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `<leader>ccc`                     | continue the cwd's last claude chat (`claude --continue`) , in a terminal buffer in the current window                           |
| `<leader>ccr`                     | claude's own resume picker for the cwd's sessions                                                                                |
| `<leader>cco`                     | open a new claude chat in the cwd                                                                                                |
| `<leader>ccs`                     | restart the claude in this buffer and resume the same chat , see [restarting](#restarting)                                       |
| `<leader>cac`                     | continue the cwd's last agy chat (`agy --continue`) , in a terminal buffer in the current window                                 |
| `<leader>car`                     | resume an agy session in the cwd (`agy --resume`)                                                                                |
| `<leader>cao`                     | open a new agy chat in the cwd                                                                                                   |
| `<leader>cm`                      | mark the current claude or agy chat buffer as the "main" chat (defaults to the first chat opened)                                |
| `<leader>cl`                      | toggle live voice dictation to the current chat (or the main chat) in a small auto-growing float; press again to send            |
| `<leader>cx`                      | cancel active voice dictation without sending                                                                                    |
| `<leader>fc`                      | pick an open claude or antigravity (`agy`) chat (with claude / agy icons). `<C-d>` deletes it , `<C-s>` sets it as main          |
| `<leader>fe` → `cc`/`cr`/`co`, `ac`/`ar`/`ao` | the same continue / resume / open in the picked folder for claude or agy. works from `:Marks` too                    |

when claude started by the keymaps (or `:terminal claude`) quits cleanly , ex. `/exit` , its buffer is deleted the same way as `<C-d>` in `<leader>fc`: the window shows the alternate buffer , another one , or oil. a non zero exit keeps the buffer so the error can be read. claude started from a shell drops back to that shell instead.

resume and continue only look at the cwd's chats. for another folder (or a marked one) , use `<leader>fe` → `cr`.

## voice dictation & main chat

optional (linux only) , auto-detected from `whisperctl` (whisperd) , `pw-record` (PipeWire) and `python3`. on machines without them , `<leader>cl` , `<leader>cx` , `<leader>cm` and the `<C-s>` picker action are skipped.

one open chat buffer (claude or agy) is tracked as the **main** chat , defaulting to the first one opened. change it with `<leader>cm` in a chat buffer or `<C-s>` in `<leader>fc` (marked with `★`).

`<leader>cl` toggles live voice dictation through `pw-record` and `whisperctl transcribe` ([claude/bin/nvim_dictate.py](../../claude/bin/nvim_dictate.py)):

- if you're on a chat buffer , it targets that buffer; otherwise it targets the main chat buffer
- if the target chat is visible in a window , an auto-growing floating window (capped at 15 lines) opens at the bottom of that chat window without taking focus , so you can keep scrolling and reading the chat while talking. if the target chat isn't visible , no float is shown
- while dictating , a green-to-red dB voice meter (yellow at `-24 dB` , faint green square on silence) appears after the memory number in the statusline , and a mic icon appears next to `[bufnr]` in the target chat's winbar
- press `<leader>cl` again to finish transcribing and send the text to the target chat , or `<leader>cx` to cancel and discard it

## restarting

claude has no restart command , so `<leader>cs` does the `/exit` and `claude --resume <id>` by hand , to pick up changed settings , skills , mcp servers or a claude update. it clears what's typed in claude's input first (`<Esc>` `ggdG` when `editorMode` is `vim` in claude's `settings.json` , else `<C-u>`) , types `/exit` , and reads the session id claude prints when it quits. then:

- claude started by the keymaps (or `:terminal claude`): a new buffer resumes the chat , in every window the old one was in , and the old buffer is deleted. its `:TermName` carries over
- claude started from a shell: the same shell runs `claude --resume <id>`

an empty chat prints no id , so it's `--continue` instead. if claude doesn't quit within 15s (ex. a prompt took the keys) it gives up , and a later `/exit` is a plain one.

## how claude knows it's inside nvim

- every instance started here gets a line in its system prompt saying it's in buffer n of your nvim , and to load the `nvim` skill before touching the editor
- `$NVIM` (nvim's server address) and `$CLAUDE_NVIM_BUF` (its own terminal buffer) are set in its environment
- the skill shows it how to run lua in this nvim with [nvim-lua](../../claude/skills/nvim/scripts/nvim-lua) (list buffers and windows , edit buffers with unsaved changes , run commands , show its chat in a window) and the rules: don't take your focus , nothing that waits for input
- a second skill , [nvim-config](../../claude/skills/nvim-config/SKILL.md) , is for when claude changes this config: where things go , the [guidelines](../guidelines/) to follow , which docs to update (CHANGELOG ...) , and testing the change in your nvim. then it applies it live with [apply.lua](../../claude/skills/nvim-config/scripts/apply.lua) (reloads a `core/` module or a plugin's config , and presses enter on the "Press ENTER" prompt a reload can leave) , or tells you to restart when it can't

on startup both skill folders are linked into `~/.ai/skills/` (falling back to `~/.claude/skills/` or `$CLAUDE_CONFIG_DIR/skills/` if `~/.ai` doesn't exist) by [claude/link.lua](../../claude/link.lua) , which the bootstrap scripts run too (or by hand: `nvim -l ~/.config/nvim/claude/link.lua`). if something is already there , or the target folder doesn't exist yet , it warns instead , see [suppress_link_warnings](local_settings.md#suppress_link_warnings). the `~/.ai` repo gitignores the links , so the skills are only tracked here.

## claude started by hand in a `:terminal`

inside nvim terminals , `claude` is an alias for the [nvim_claude](../../shell/bin/nvim_claude) wrapper (set up by [shell/nvim.bash](../../shell/nvim.bash) and [nvim.fish](../../shell/nvim.fish) , see [files.md](../files.md#shell)). so `claude` , and aliases like `cc` that call it , work like the keymaps:

- it gets the same system prompt
- it tells nvim when it starts and quits , so `<leader>fc` lists it and the statusline / winbar shows `(claude) <folder>` while it runs

subcommands (`claude mcp` , `claude update` ...) and output going to a pipe or file just run claude. without the wrapper (`command claude`) , `<leader>fc` still finds it from the process tree and the skill still works , it just isn't told it's inside nvim.
