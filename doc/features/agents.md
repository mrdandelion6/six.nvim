# agents

coding agent chats in terminal buffers: claude code (`claude`) and antigravity (`agy`). they know they're inside this nvim and can drive it. the code is in [core/agents/](../../lua/core/agents/init.lua) , with one entry per CLI in [clis.lua](../../lua/core/agents/clis.lua) (adding a CLI is one more entry there) and dictation in [dictate.lua](../../lua/core/agents/dictate.lua). the skills are in [ai/skills/](../../ai/skills/nvim/SKILL.md) , shared with both through `~/.ai`.

each CLI's keymaps and `<leader>fe` entries are only made when it's installed. with neither installed: no keymaps , no skill link.

## keymaps

| keys                              | what it does                                                                                                                     |
| --------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `<leader>ccc`                     | continue the cwd's last claude chat (`claude --continue`) , in a terminal buffer in the current window                           |
| `<leader>ccr`                     | claude's own resume picker for the cwd's sessions                                                                                |
| `<leader>cco`                     | open a new claude chat in the cwd                                                                                                |
| `<leader>cs`                      | restart the claude or agy in this buffer and resume the same chat , see [restarting](#restarting)                                |
| `<leader>cac`                     | continue the cwd's last agy chat (`agy --continue`) , in a terminal buffer in the current window                                 |
| `<leader>car`                     | agy's own resume picker (types `/resume` into a new chat) , it lists every folder's sessions                                     |
| `<leader>cao`                     | open a new agy chat in the cwd                                                                                                   |
| `<leader>cm`                      | mark the current claude or agy chat buffer as the "main" chat (defaults to the first chat opened)                                |
| `<leader>cd`                      | start voice dictation to the current chat (or the main chat) in a small auto-growing float; again to move in and edit the text   |
| `<CR>` (normal , while dictating) | send the dictation , from any buffer                                                                                             |
| `<leader>cx`                      | pause voice dictation , again to resume                                                                                          |
| `<leader>cxx`                     | cancel voice dictation without sending (the second `x` within `timeoutlen` , 300ms)                                              |
| `<leader>fc`                      | pick an open claude or antigravity (`agy`) chat (with claude / agy icons) , most recently used first , the current one last. `<C-d>` deletes it , `<C-s>` sets it as main          |
| `<leader>fe` → `cc`/`cr`/`co`, `ac`/`ar`/`ao` | the same continue / resume / open in the picked folder for claude or agy. works from `:Marks` too                    |

when claude started by the keymaps (or `:terminal claude`) quits cleanly , ex. `/exit` , its buffer is deleted the same way as `<C-d>` in `<leader>fc`: the window shows the alternate buffer , another one , or oil. a non zero exit keeps the buffer so the error can be read. claude started from a shell drops back to that shell instead.

resume and continue only look at the cwd's chats (agy's resume picker shows them all). for another folder (or a marked one) , use `<leader>fe` → `cr`.

## voice dictation & main chat

optional (linux only) , auto-detected from `whisperctl` (whisperd) , `pw-record` (PipeWire) and `python3`. on machines without them , `<leader>cd` , `<leader>cx` , `<leader>cm` and the `<C-s>` picker action are skipped.

one open chat buffer (claude or agy) is tracked as the **main** chat , defaulting to the first one opened. change it with `<leader>cm` in a chat buffer or `<C-s>` in `<leader>fc` (marked with `★`).

`<leader>cd` starts live voice dictation through `pw-record` and `whisperctl transcribe` ([ai/bin/nvim_dictate.py](../../ai/bin/nvim_dictate.py)):

- if you're on a chat buffer , it targets that buffer; otherwise it targets the main chat buffer
- if the target chat is visible in a window , an auto-growing floating window (capped at 15 lines) opens at the bottom of that chat window without taking focus , so you can keep scrolling and reading the chat while talking. if the target chat isn't visible , no float is shown until you press `<leader>cd` again
- while dictating , a green-to-red dB voice meter (yellow at `-24 dB` , faint green square on silence) appears after the memory number in the statusline , and a mic icon appears next to `[bufnr]` in the target chat's winbar
- `<CR>` in normal mode , from any buffer , finishes transcribing and sends the text to the target chat. buffer-local `<CR>` maps (oil , quickfix , fugitive) still win in their own buffers. once dictation ends , `<CR>` goes back to what it was
- `<leader>cx` pauses right away: the mic is closed , the text so far stays , and a pause icon replaces the mic and the meter. `<leader>cx` again resumes , `<CR>` sends without resuming. a second `x` within `timeoutlen` (`<leader>cxx`) cancels and discards it , paused or not
- press `<leader>cd` again to move into the float (opening it over the current window if the chat isn't visible). it's a normal buffer: edit the text any way you like , and what's in it is what gets sent. `<CR>` sends from insert mode there too , `<S-CR>` adds a new line. dictation keeps going while you edit: new text is added at the end , and only what whisper is still refining there gets replaced. that part is settled after a 2 second pause (or a shorter one once it is about 12 seconds long) , so pause before editing the last thing you said. `<leader>cd` in the float goes back to the window you came from
- the "Hey Bonnie" / "Hey Clyde" listener (whisper-agent) lets go of the mic while you dictate , paused or not
- names it keeps getting wrong go in `vocabulary` in `~/.config/whisperd/config`

## restarting

claude and agy have no restart command , so `<leader>cs` does the `/exit` and `claude --resume <id>` (`agy --conversation <id>`) by hand , to pick up changed settings , skills , mcp servers or an update. it clears what's typed in the input first (`<Esc>` `ggdG` when `editorMode` is `vim` in claude's `settings.json` , else `<C-u>`) , types `/exit` , and reads the session id printed when it quits. then:

- started by the keymaps (or `:terminal claude`): a new buffer resumes the chat , in every window the old one was in , and the old buffer is deleted. its `:TermName` carries over
- started from a shell: the same shell runs the resume command

an empty chat prints no id , so it's `--continue` instead. if it doesn't quit within 15s (ex. a prompt took the keys) it gives up , and a later `/exit` is a plain one.

## how an agent knows it's inside nvim

- every claude started here gets a line in its system prompt (agy has no flag for that , it finds the `nvim` skill through `~/.ai/skills` and `$NVIM`) saying it's in buffer n of your nvim , and to load the `nvim` skill before touching the editor
- `$NVIM` (nvim's server address) and `$NVIM_AGENT_BUF` (its own terminal buffer) are set in its environment
- the skill shows it how to run lua in this nvim with [nvim-lua](../../ai/skills/nvim/scripts/nvim-lua) (list buffers and windows , edit buffers with unsaved changes , run commands , show its chat in a window) and the rules: don't take your focus , nothing that waits for input
- a second skill , [nvim-config](../../ai/skills/nvim-config/SKILL.md) , is for when an agent changes this config: where things go , the [guidelines](../guidelines/) to follow , which docs to update (CHANGELOG ...) , and testing the change in your nvim. then it applies it live with [apply.lua](../../ai/skills/nvim-config/scripts/apply.lua) (reloads a `core/` module or a plugin's config , and presses enter on the "Press ENTER" prompt a reload can leave) , or tells you to restart when it can't

on startup both skill folders are linked into `~/.ai/skills/` (falling back to `~/.claude/skills/` or `$CLAUDE_CONFIG_DIR/skills/` if `~/.ai` doesn't exist) by [ai/link.lua](../../ai/link.lua) , which the bootstrap scripts run too (or by hand: `nvim -l ~/.config/nvim/ai/link.lua`). if something is already there , or the target folder doesn't exist yet , it warns instead , see [suppress_link_warnings](local_settings.md#suppress_link_warnings). the `~/.ai` repo gitignores the links , so the skills are only tracked here.

## agents started by hand in a `:terminal`

inside nvim terminals , `claude` and `agy` are aliases for the [nvim_agent](../../shell/bin/nvim_agent) wrapper (`nvim_agent claude` , `nvim_agent agy`) (set up by [shell/nvim.bash](../../shell/nvim.bash) and [nvim.fish](../../shell/nvim.fish) , see [files.md](../files.md#shell)). so `claude` , and aliases like `cc` that call it , work like the keymaps:

- claude gets the same system prompt
- it tells nvim when it starts and quits (OSC 51 `agent:start;<cli>;<pwd>` and `agent:exit`) , so `<leader>fc` lists it and the statusline / winbar shows `(claude) <folder>` or `(agy) <folder>` while it runs

subcommands (`claude mcp` , `agy update` ...) and output going to a pipe or file just run the CLI. without the wrapper (`command claude`) , `<leader>fc` still finds it from the process tree and the skill still works , it just isn't told it's inside nvim.
