-- CLAUDE CODE:
-- claude code instances in terminal buffers. everything here is behind
-- M.available() , so on a machine without the `claude` executable no keymap ,
-- autocmd or skill link is made.
-- the instances started here know they're inside this nvim: their system prompt
-- says so , $CLAUDE_NVIM_BUF is their own terminal buffer , and the `nvim`
-- skill (claude/skills/nvim , linked into ~/.ai/skills by core/links.lua) shows them how to
-- drive it through $NVIM. see doc/features/claude.md
local M = {}

local marked = require 'core.marked_paths'

function M.available()
  return vim.fn.executable 'claude' == 1
end

function M.agy_available()
  return vim.fn.executable 'agy' == 1
end

-- optional linux-only voice dictation (<leader>cl): needs whisperd (whisperctl) ,
-- PipeWire (pw-record) and python3. auto-detected so machines without whisperd
-- don't get broken keymaps
function M.dictate_available()
  if not require('core.platform').is_linux() then
    return false
  end
  local has_whisper = vim.fn.executable 'whisperctl' == 1
    or vim.fn.executable(vim.fn.expand '~/.local/bin/whisperctl') == 1
  return has_whisper and vim.fn.executable 'pw-record' == 1 and vim.fn.executable 'python3' == 1
end

-- ~/.claude , or wherever $CLAUDE_CONFIG_DIR moves it
function M.dir()
  local dir = vim.env.CLAUDE_CONFIG_DIR
  if dir == nil or dir == '' then
    dir = vim.fs.joinpath(vim.fn.expand '~', '.claude')
  end
  return dir
end

-- added to each instance's system prompt , so it knows the setup from the start.
-- the text is in the skill folder , so the claude shell wrapper (shell/bin/nvim_claude)
-- can read the same file
local function system_prompt(buf)
  local file = vim.fs.joinpath(vim.fn.stdpath 'config', 'claude', 'skills', 'nvim', 'system_prompt.md')
  local ok, lines = pcall(vim.fn.readfile, file)
  local text = ok and vim.trim(table.concat(lines, ' ')) or ''
  return text .. ' Your terminal buffer is ' .. buf .. ' ($CLAUDE_NVIM_BUF).'
end

-- 'claude' or 'agy' if process `pid` or one under it is one of them. a few
-- levels deep , for instances started by hand in a :terminal (shell , then cli)
local function runs_agent(pid, depth)
  depth = depth or 0
  local ok, proc = pcall(vim.api.nvim_get_proc, pid)
  if ok and type(proc) == 'table' then
    local name = proc.name or ''
    if name:match '^claude' then
      return 'claude'
    end
    if name == 'agy' or name:match '^agy%.' then
      return 'agy'
    end
  end
  if depth >= 3 then
    return nil
  end
  local ok_kids, kids = pcall(vim.api.nvim_get_proc_children, pid)
  for _, kid in ipairs(ok_kids and kids or {}) do
    local kind = runs_agent(kid, depth + 1)
    if kind then
      return kind
    end
  end
  return nil
end

-- 'claude' , 'agy' , or nil for a terminal buffer
local function agent_kind(buf)
  if not (vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == 'terminal') then
    return nil
  end
  if vim.b[buf].claude_cwd then
    return 'claude'
  end
  if vim.b[buf].agy_cwd then
    return 'agy'
  end
  local pid = vim.b[buf].terminal_job_pid
  return pid and runs_agent(pid) or nil
end

-- the folder claude or agy runs in: where it was started from here , or the
-- shell's last pwd (notify_nvim) , or the folder the terminal was opened in
local function cwd(buf)
  local dir = vim.b[buf].claude_cwd or vim.b[buf].agy_cwd
  if not dir and vim.b[buf].terminal_pwd and vim.b[buf].terminal_pwd ~= '' then
    dir = vim.b[buf].terminal_pwd
  end
  return dir or vim.api.nvim_buf_get_name(buf):match '^term://(.-)//'
end

function M.folder(buf)
  return vim.fn.fnamemodify(cwd(buf) or '?', ':~')
end

-- the claude and agy terminal buffers , oldest first: the ones started here
-- (even after claude exits) , and any other terminal running claude or agy
function M.instances()
  local list = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if agent_kind(buf) then
      table.insert(list, buf)
    end
  end
  return list
end

-- start claude in `opts.cwd` (default: the cwd) with `opts.args` , in a new
-- terminal buffer shown in window `opts.win` (default: the current one , false:
-- none). returns the buffer
function M.start(opts)
  opts = opts or {}
  local dir = marked.normalize(opts.cwd or vim.g.start_dir or vim.fn.getcwd())
  if vim.fn.isdirectory(dir) == 0 then
    vim.notify('Not a folder: ' .. dir, vim.log.levels.WARN)
    return
  end
  local win = opts.win == nil and vim.api.nvim_get_current_win() or opts.win
  local buf = vim.api.nvim_create_buf(true, false)
  if win then
    vim.api.nvim_win_set_buf(win, buf)
  end
  local cmd = { 'claude', '--append-system-prompt', system_prompt(buf) }
  vim.list_extend(cmd, opts.args or {})
  -- term = true runs it in the current buffer , so make the new one current for it
  local job = vim.api.nvim_buf_call(buf, function()
    return vim.fn.jobstart(cmd, {
      term = true,
      cwd = dir,
      env = { NVIM = vim.v.servername, CLAUDE_NVIM_BUF = tostring(buf) },
    })
  end)
  if job <= 0 then
    vim.notify('Could not start claude', vim.log.levels.ERROR)
    return
  end
  vim.b[buf].claude_cwd = dir
  if not (vim.g.claude_main_buf and agent_kind(vim.g.claude_main_buf)) then
    vim.g.claude_main_buf = buf
  end
  if win == vim.api.nvim_get_current_win() then
    vim.cmd.startinsert()
  end
  return buf
end

-- claude's own session picker , for the sessions started in `cwd`
function M.resume(cwd)
  M.start { cwd = cwd, args = { '--resume' } }
end

-- the last session started in `cwd` , no picker
function M.continue(cwd)
  M.start { cwd = cwd, args = { '--continue' } }
end

-- start agy in `opts.cwd` (default: the cwd) with `opts.args` , in a new
-- terminal buffer shown in window `opts.win` (default: the current one , false:
-- none). returns the buffer
function M.start_agy(opts)
  opts = opts or {}
  local dir = marked.normalize(opts.cwd or vim.g.start_dir or vim.fn.getcwd())
  if vim.fn.isdirectory(dir) == 0 then
    vim.notify('Not a folder: ' .. dir, vim.log.levels.WARN)
    return
  end
  local win = opts.win == nil and vim.api.nvim_get_current_win() or opts.win
  local buf = vim.api.nvim_create_buf(true, false)
  if win then
    vim.api.nvim_win_set_buf(win, buf)
  end
  local cmd = { 'agy' }
  vim.list_extend(cmd, opts.args or {})
  local job = vim.api.nvim_buf_call(buf, function()
    return vim.fn.jobstart(cmd, {
      term = true,
      cwd = dir,
      env = { NVIM = vim.v.servername },
    })
  end)
  if job <= 0 then
    vim.notify('Could not start agy', vim.log.levels.ERROR)
    return
  end
  vim.b[buf].agy_cwd = dir
  if not (vim.g.claude_main_buf and agent_kind(vim.g.claude_main_buf)) then
    vim.g.claude_main_buf = buf
  end
  if win == vim.api.nvim_get_current_win() then
    vim.cmd.startinsert()
  end
  return buf
end

function M.resume_agy(cwd)
  M.start_agy { cwd = cwd, args = { '--resume' } }
end

function M.continue_agy(cwd)
  M.start_agy { cwd = cwd, args = { '--continue' } }
end

-- close claude buffer `buf` (and end claude in it) without closing nvim or
-- any window. the same as <leader>ft's <C-d> , see core/terminals.lua
function M.delete(buf)
  require('core.terminals').delete(buf)
end

-- true if claude or agy runs straight in the terminal of `buf` , not under a shell
local function direct(buf)
  local cmd = vim.api.nvim_buf_get_name(buf):match '^term://.-//%d+:(.*)$' or ''
  local bin = vim.fs.basename(vim.split(cmd, ' ')[1])
  return bin:match '^claude' ~= nil or bin == 'agy' or bin:match '^agy%.' ~= nil
end

-- the session claude printed when it quit: "claude --resume <id>"
local function session_id(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  for i = #lines, 1, -1 do
    local id = lines[i]:match 'claude %-%-resume (%x+%-%x+%-%x+%-%x+%-%x+)'
    if id then
      return id
    end
  end
end

-- the args that bring back the session claude in `buf` just quit. --continue
-- (the cwd's last chat) if it printed no id , ex. an empty chat
local function resume_args(buf)
  local id = session_id(buf)
  return id and { '--resume', id } or { '--continue' }
end

-- claude in buffer `old` quit for a restart: start it again in a new buffer ,
-- shown in every window `old` was in , then drop `old`
local function relaunch(old)
  local wins = vim.fn.win_findbuf(old)
  local cur = vim.api.nvim_get_current_win()
  local first = vim.list_contains(wins, cur) and cur or wins[1] or false
  local buf = M.start { cwd = cwd(old), args = resume_args(old), win = first }
  if not buf then
    return
  end
  for _, win in ipairs(wins) do
    if win ~= first then
      vim.api.nvim_win_set_buf(win, buf)
    end
  end
  vim.b[buf].term_name = vim.b[old].term_name
  vim.api.nvim_buf_delete(old, { force = true })
end

-- claude's input box is in vim mode when its settings say so
local function vim_mode()
  local file = vim.fs.joinpath(M.dir(), 'settings.json')
  local ok, settings = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(file), '\n'))
  end)
  return ok and type(settings) == 'table' and settings.editorMode == 'vim'
end

-- restart claude in buffer `buf` (default: the current one) , like /exit and then
-- `claude --resume <id>` by hand. it clears what's typed in claude's input
-- (in vim mode <Esc> ggdG , else <C-u>) and types /exit. the TermClose (claude
-- run straight in the terminal) or "claude:exit" (claude under a shell) autocmd
-- in M.setup does the rest. picks up changed settings , skills , mcp servers ...
function M.restart(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if agent_kind(buf) ~= 'claude' then
    vim.notify('Not a claude buffer', vim.log.levels.WARN)
    return
  end
  local chan = vim.bo[buf].channel
  if vim.fn.jobwait({ chan }, 0)[1] ~= -1 then
    vim.notify('Claude already quit in this buffer', vim.log.levels.WARN)
    return
  end
  local stamp = vim.uv.hrtime()
  vim.b[buf].claude_restart = stamp
  -- each step waits a bit. <Esc> waits longer , or claude reads it and the next
  -- key as one alt key (150ms wasn't enough)
  local steps = vim_mode() and { '\27', 'ggdGi', '/exit', '\r' } or { '\21', '/exit', '\r' }
  local wait = 0
  for _, keys in ipairs(steps) do
    vim.defer_fn(function()
      pcall(vim.fn.chansend, chan, keys)
    end, wait)
    wait = wait + (keys == '\27' and 500 or 150)
  end
  -- claude didn't quit (ex. a prompt took the keys): a later /exit is a plain one
  vim.defer_fn(function()
    if vim.api.nvim_buf_is_valid(buf) and vim.b[buf].claude_restart == stamp then
      vim.b[buf].claude_restart = nil
      vim.notify('Claude did not quit , no restart', vim.log.levels.WARN)
    end
  end, 15000)
end

local function rgb(r, g, b, text)
  return string.format('\27[38;2;%d;%d;%dm%s\27[0m', r, g, b, text)
end

local function has_icon_font()
  return vim.fn.filereadable(vim.fn.expand '~/.local/share/fonts/SixNvimIcons.ttf') == 1
end

-- icons for <leader>fc rows (custom SixNvimIcons color font , falling back to
-- nerd font glyphs , then text tags)
local function agent_tag(kind)
  if has_icon_font() then
    -- custom color bitmap glyphs in ~/.local/share/fonts/SixNvimIcons.ttf
    local icon = kind == 'agy' and '\u{e0f1}' or '\u{e0f0}'
    return icon, icon
  end
  if vim.g.have_nerd_font then
    if kind == 'agy' then
      return '\u{f303}', rgb(66, 133, 244, '\u{f303}')
    end
    return '\u{f0bc9}', rgb(217, 119, 87, '\u{f0bc9}')
  end
  local text = kind == 'agy' and '[AGY]' or '[Claude]'
  return text, kind == 'agy' and rgb(66, 133, 244, text) or rgb(217, 119, 87, text)
end

-- the "main" chat buffer (claude or agy) , targeted by <leader>cl when the
-- cursor isn't on a chat buffer. defaults to the first open chat
function M.main()
  local buf = vim.g.claude_main_buf
  if buf and agent_kind(buf) then
    return buf
  end
  local first = M.instances()[1]
  vim.g.claude_main_buf = first
  return first
end

local function refresh_bars(place)
  local ok, ll = pcall(require, 'lualine')
  if ok and type(ll.refresh) == 'function' then
    pcall(ll.refresh, { scope = 'tabpage', place = place or { 'statusline', 'winbar' } })
  else
    vim.cmd.redrawstatus { bang = true }
  end
end

-- mark `buf` (default: current) as the main chat buffer
function M.set_main(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if not agent_kind(buf) then
    vim.notify('Not a chat buffer', vim.log.levels.WARN)
    return
  end
  vim.g.claude_main_buf = buf
  vim.notify('Main chat: [' .. buf .. '] ' .. M.folder(buf), vim.log.levels.INFO)
  refresh_bars()
end

-- voice dictation state (<leader>cl / <leader>cx). while active , a live
-- helper (claude/bin/nvim_dictate.py) streams dB levels for the statusline
-- meter and phrase transcripts into a scratch buffer. if the target chat is
-- visible in a window , a small auto-growing float (max 15 lines) sits at the
-- bottom of that window without taking focus.
local dict = nil

function M.dictation_state()
  if not dict then
    return nil
  end
  return {
    state = dict.state,
    db = dict.display_db,
    silent = dict.silent and dict.display_db <= -47.5,
    target_buf = dict.target_buf,
  }
end

function M.dictation_target()
  return dict and dict.target_buf or nil
end

local function find_target_win(buf)
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return nil
  end
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative == '' then
      return win
    end
  end
  return nil
end

local function close_dict_float()
  if dict and dict.float_win and vim.api.nvim_win_is_valid(dict.float_win) then
    pcall(vim.api.nvim_win_close, dict.float_win, true)
  end
  if dict then
    dict.float_win = nil
    dict.target_win = nil
  end
end

local function update_dict_float()
  if not dict or not vim.api.nvim_buf_is_valid(dict.scratch_buf) then
    return
  end
  local twin = find_target_win(dict.target_buf)
  if not twin then
    close_dict_float()
    return
  end
  local tw = vim.api.nvim_win_get_width(twin)
  local th = vim.api.nvim_win_get_height(twin)
  local tpos = vim.api.nvim_win_get_position(twin)
  local width = math.max(16, tw - 2)
  local max_h = math.max(1, math.min(15, th - 3))
  local stl_row = vim.o.lines - vim.o.cmdheight - 1
  -- last row inside twin , strictly above the global statusline
  local bottom_row = math.min(tpos[1] + th - 1, stl_row - 1)
  local icon = dict.state == 'transcribing' and '…'
    or (vim.g.have_nerd_font and '󰍬' or '(mic)')
  local title = { { ' [' .. dict.target_buf .. '] ' .. icon .. ' ', 'ClaudeDictateTitle' } }

  local function make_cfg(h)
    return {
      relative = 'editor',
      row = math.max(tpos[1], bottom_row - (h + 1)),
      col = tpos[2],
      width = width,
      height = h,
      style = 'minimal',
      border = 'rounded',
      title = title,
      title_pos = 'left',
      zindex = 45,
    }
  end

  if not (dict.float_win and vim.api.nvim_win_is_valid(dict.float_win)) then
    dict.float_win = vim.api.nvim_open_win(dict.scratch_buf, false, make_cfg(1))
    vim.wo[dict.float_win].wrap = true
    vim.wo[dict.float_win].linebreak = true
    vim.wo[dict.float_win].cursorline = false
    vim.wo[dict.float_win].winblend = 0
    vim.wo[dict.float_win].winhighlight = 'FloatBorder:ClaudeDictateBorder'
  else
    local cur_h = vim.api.nvim_win_get_height(dict.float_win)
    pcall(vim.api.nvim_win_set_config, dict.float_win, make_cfg(cur_h))
  end

  local ok_h, th_info = pcall(vim.api.nvim_win_text_height, dict.float_win, {})
  local needed = (ok_h and th_info and th_info.all) or vim.api.nvim_buf_line_count(dict.scratch_buf)
  local height = math.max(1, math.min(max_h, needed))
  if height ~= vim.api.nvim_win_get_height(dict.float_win) then
    pcall(vim.api.nvim_win_set_config, dict.float_win, make_cfg(height))
  end

  -- scroll float to the latest line without stealing focus
  local lcount = vim.api.nvim_buf_line_count(dict.scratch_buf)
  pcall(vim.api.nvim_win_set_cursor, dict.float_win, { lcount, 0 })
  dict.target_win = twin
end

local function render_dict_text()
  if not dict or not vim.api.nvim_buf_is_valid(dict.scratch_buf) then
    return
  end
  local full = dict.committed
  if dict.partial ~= '' then
    full = full == '' and dict.partial or (full .. ' ' .. dict.partial)
  end
  vim.api.nvim_buf_set_lines(dict.scratch_buf, 0, -1, false, { full })
  update_dict_float()
end

local function update_dict_partial(text)
  if not dict then
    return
  end
  text = vim.trim(text or '')
  if text == '' then
    return
  end
  dict.partial = text
  render_dict_text()
end

local function commit_dict_text(text)
  if not dict then
    return
  end
  text = vim.trim(text or '')
  if text ~= '' then
    dict.committed = dict.committed == '' and text or (dict.committed .. ' ' .. text)
  end
  dict.partial = ''
  render_dict_text()
end

local function send_to_chat(buf, text)
  if not (buf and vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == 'terminal') then
    vim.notify('Target chat buffer is no longer open', vim.log.levels.WARN)
    return
  end
  local chan = vim.bo[buf].channel
  if vim.fn.jobwait({ chan }, 0)[1] ~= -1 then
    vim.notify('Target chat buffer already exited', vim.log.levels.WARN)
    return
  end
  -- bracketed paste keeps multi-line / long input intact before submitting
  pcall(vim.fn.chansend, chan, '\27[200~' .. text .. '\27[201~')
  vim.defer_fn(function()
    if vim.api.nvim_buf_is_valid(buf) then
      pcall(vim.fn.chansend, chan, '\r')
    end
  end, 80)
end

local function cleanup_dict()
  if not dict then
    return
  end
  local d = dict
  dict = nil
  if d.anim_timer then
    pcall(vim.uv.timer_stop, d.anim_timer)
    pcall(vim.uv.close, d.anim_timer)
  end
  if d.stop_timer then
    pcall(vim.uv.timer_stop, d.stop_timer)
    pcall(vim.uv.close, d.stop_timer)
  end
  if d.augroup then
    pcall(vim.api.nvim_del_augroup_by_id, d.augroup)
  end
  if d.float_win and vim.api.nvim_win_is_valid(d.float_win) then
    pcall(vim.api.nvim_win_close, d.float_win, true)
  end
  if d.scratch_buf and vim.api.nvim_buf_is_valid(d.scratch_buf) then
    pcall(vim.api.nvim_buf_delete, d.scratch_buf, { force = true })
  end
  refresh_bars()
end

local function finish_dict_and_send()
  if not dict then
    return
  end
  local target = dict.target_buf
  local text = ''
  if vim.api.nvim_buf_is_valid(dict.scratch_buf) then
    text = vim.trim(table.concat(vim.api.nvim_buf_get_lines(dict.scratch_buf, 0, -1, false), '\n'))
  end
  cleanup_dict()
  if text ~= '' then
    send_to_chat(target, text)
  end
end

-- toggle voice dictation (<leader>cl): first press starts listening to the
-- current chat buffer (or the main chat buffer if not on one) , second press
-- stops , finishes transcribing , and sends the text to that chat
function M.listen()
  if dict then
    if dict.state == 'transcribing' then
      return
    end
    dict.state = 'transcribing'
    update_dict_float()
    refresh_bars()
    pcall(vim.fn.chansend, dict.job, 'stop\n')
    local t = vim.uv.new_timer()
    dict.stop_timer = t
    t:start(
      6000,
      0,
      vim.schedule_wrap(function()
        if dict and dict.stop_timer == t then
          pcall(vim.fn.jobstop, dict.job)
          finish_dict_and_send()
        end
      end)
    )
    return
  end

  if not M.dictate_available() then
    vim.notify('Voice dictation needs whisperctl , pw-record and python3 (linux)', vim.log.levels.WARN)
    return
  end
  local cur = vim.api.nvim_get_current_buf()
  local target = agent_kind(cur) and cur or M.main()
  if not target then
    vim.notify('No chat buffer open', vim.log.levels.WARN)
    return
  end

  local script = vim.fs.joinpath(vim.fn.stdpath 'config', 'claude', 'bin', 'nvim_dictate.py')
  local sbuf = vim.api.nvim_create_buf(false, true)
  vim.bo[sbuf].buftype = 'nofile'
  vim.bo[sbuf].bufhidden = 'wipe'
  vim.bo[sbuf].swapfile = false
  vim.bo[sbuf].filetype = 'markdown'

  local group = vim.api.nvim_create_augroup('claude_dictate', { clear = true })
  dict = {
    state = 'recording',
    target_db = -48,
    display_db = -48,
    silent = true,
    target_buf = target,
    scratch_buf = sbuf,
    committed = '',
    partial = '',
    float_win = nil,
    target_win = nil,
    augroup = group,
    job = nil,
    anim_timer = nil,
    stop_timer = nil,
  }

  -- 60 FPS easing loop so the statusline voice bar glides smoothly
  local anim = vim.uv.new_timer()
  dict.anim_timer = anim
  local this_dict_anim = dict
  local last_drawn_db = -48
  local last_drawn_silent = true
  anim:start(
    16,
    16,
    vim.schedule_wrap(function()
      if dict ~= this_dict_anim or dict.state ~= 'recording' then
        return
      end
      local target_v = dict.silent and -48 or math.max(-48, math.min(0, dict.target_db))
      local alpha = target_v > dict.display_db and 0.35 or 0.14
      dict.display_db = dict.display_db + (target_v - dict.display_db) * alpha
      if math.abs(dict.display_db - target_v) < 0.08 then
        dict.display_db = target_v
      end
      local cur_silent = dict.silent and dict.display_db <= -47.5
      if math.abs(dict.display_db - last_drawn_db) >= 0.15 or cur_silent ~= last_drawn_silent then
        last_drawn_db = dict.display_db
        last_drawn_silent = cur_silent
        refresh_bars { 'statusline' }
      end
    end)
  )

  update_dict_float()

  vim.api.nvim_create_autocmd({ 'WinResized', 'BufWinEnter', 'BufWinLeave', 'WinClosed' }, {
    group = group,
    callback = function()
      vim.schedule(update_dict_float)
    end,
  })
  vim.api.nvim_create_autocmd({ 'TextChanged', 'TextChangedI' }, {
    group = group,
    buffer = sbuf,
    callback = update_dict_float,
  })

  local partial = ''
  local this_dict = dict

  local job = vim.fn.jobstart({ 'python3', script }, {
    stdout_buffered = false,
    on_stdout = function(_, data)
      if dict ~= this_dict or not data then
        return
      end
      for i, chunk in ipairs(data) do
        if i == 1 then
          chunk = partial .. chunk
          partial = ''
        end
        if i == #data then
          partial = chunk
        elseif chunk ~= '' then
          local ok, msg = pcall(vim.json.decode, chunk)
          if ok and type(msg) == 'table' then
            if msg.type == 'level' then
              dict.target_db = tonumber(msg.db) or -48
              dict.silent = msg.silent == true
            elseif msg.type == 'partial' then
              update_dict_partial(msg.text)
            elseif msg.type == 'commit' or msg.type == 'text' then
              commit_dict_text(msg.text)
            elseif msg.type == 'error' then
              vim.notify('Dictation: ' .. tostring(msg.message), vim.log.levels.WARN)
            elseif msg.type == 'done' then
              finish_dict_and_send()
            end
          end
        end
      end
    end,
    on_exit = function()
      if dict == this_dict then
        if dict.state == 'transcribing' then
          finish_dict_and_send()
        else
          cleanup_dict()
        end
      end
    end,
  })

  if job <= 0 then
    cleanup_dict()
    vim.notify('Could not start dictation helper', vim.log.levels.ERROR)
    return
  end
  dict.job = job
  refresh_bars()
end

-- cancel active dictation (<leader>cx) without sending anything
function M.cancel_listen()
  if not dict then
    return
  end
  local job = dict.job
  cleanup_dict()
  if job then
    pcall(vim.fn.chansend, job, 'cancel\n')
    pcall(vim.fn.jobstop, job)
  end
  vim.notify('Dictation cancelled', vim.log.levels.INFO)
end

-- pick one of the open chat instances and show it in the current window.
-- <C-d> deletes the picked one (M.delete) , <C-s> sets it as main (when dictation is available)
function M.pick()
  if #M.instances() == 0 then
    vim.notify 'No chats open'
    return
  end
  local has_dictate = M.dictate_available()
  local by_row = {}
  local function rows()
    by_row = {}
    local cur_main = has_dictate and M.main() or nil
    local items, tw, bw, fw = {}, 1, 1, 1
    for _, buf in ipairs(M.instances()) do
      local kind = agent_kind(buf) or 'claude'
      local tag, colored_tag = agent_tag(kind)
      local is_main = has_dictate and buf == cur_main
      local mark = is_main and (vim.g.have_nerd_font and '★' or '*') or ' '
      local colored_mark = is_main and rgb(250, 204, 21, mark) or ' '
      local title = vim.b[buf].term_title or ''
      if title == '' or title:match '^term://' then
        title = kind
      end
      local done = vim.fn.jobwait({ vim.bo[buf].channel }, 0)[1] ~= -1
      local item = {
        buf = buf,
        tag = tag,
        colored_tag = colored_tag,
        mark = mark,
        colored_mark = colored_mark,
        id = tostring(buf),
        folder = M.folder(buf),
        title = title .. (done and '  (exited)' or ''),
      }
      tw = math.max(tw, vim.fn.strdisplaywidth(item.tag))
      bw = math.max(bw, #item.id)
      fw = math.max(fw, vim.fn.strdisplaywidth(item.folder))
      table.insert(items, item)
    end
    local out = {}
    for _, item in ipairs(items) do
      local tail = string.rep(' ', tw - vim.fn.strdisplaywidth(item.tag))
        .. '  '
        .. string.rep(' ', bw - #item.id)
        .. item.id
        .. '  '
        .. item.folder
        .. string.rep(' ', fw - vim.fn.strdisplaywidth(item.folder))
        .. '  '
        .. item.title
      local prefix = has_dictate and (item.mark .. ' ') or ''
      local colored_prefix = has_dictate and (item.colored_mark .. ' ') or ''
      by_row[vim.trim(prefix .. item.tag .. tail)] = item.buf
      table.insert(out, colored_prefix .. item.colored_tag .. tail)
    end
    return out
  end
  local function picked(selected)
    local raw = ((selected or {})[1] or ''):gsub('\27%[[%d;]*m', '')
    local buf = by_row[vim.trim(raw)]
    if buf and vim.api.nvim_buf_is_valid(buf) then
      return buf
    end
  end
  local actions = {
    ['default'] = function(selected)
      local buf = picked(selected)
      if buf then
        vim.api.nvim_win_set_buf(0, buf)
      end
    end,
    ['ctrl-d'] = {
      fn = function(selected)
        local buf = picked(selected)
        if buf then
          local kind = agent_kind(buf) or 'claude'
          M.delete(buf)
          vim.notify('Deleted ' .. kind .. ' buffer ' .. buf, vim.log.levels.INFO)
        end
      end,
      reload = true,
    },
  }
  if has_dictate then
    actions['ctrl-s'] = {
      fn = function(selected)
        local buf = picked(selected)
        if buf then
          M.set_main(buf)
        end
      end,
      reload = true,
    }
  end
  -- grayed out hints as fzf's header , like the <leader>ss session picker
  require('fzf-lua').fzf_exec(function(cb)
    for _, row in ipairs(rows()) do
      cb(row)
    end
    cb()
  end, {
    prompt = '> ',
    winopts = { title = ' Chats ', height = 0.4, width = 0.6 },
    previewer = false,
    headers = false,
    fzf_opts = {
      ['--no-sort'] = true,
      ['--header'] = has_dictate and '\n<C-d> delete buffer  <C-s> set main'
        or '\n<C-d> delete buffer',
    },
    fzf_colors = { ['header'] = { 'fg', 'Comment' } },
    actions = actions,
  })
end

function M.setup()
  local has_claude = M.available()
  local has_agy = M.agy_available()
  if not has_claude and not has_agy then
    return
  end

  local map = vim.keymap.set
  if has_claude then
    -- the claude shell wrapper (shell/bin/nvim_claude) sends OSC 51
    -- "claude:start;<pwd>" before claude runs and "claude:exit" after it quits.
    -- claude_cwd marks the terminal as a claude one for <leader>fc and the
    -- statusline's (claude) label
    vim.api.nvim_create_autocmd('TermRequest', {
      desc = 'Track claude started from a shell in a terminal',
      group = vim.api.nvim_create_augroup('claude_wrapper', { clear = true }),
      callback = function(ev)
        local seq = type(ev.data) == 'table' and ev.data.sequence or vim.v.termrequest
        local msg = type(seq) == 'string' and seq:match '^\27%]51;claude:(.*)$'
        if not msg then
          return
        end
        if msg == 'exit' then
          vim.b[ev.buf].claude_cwd = nil
          vim.b[ev.buf].claude_token = nil
          -- a <leader>ccs restart: run claude again in the same shell
          if vim.b[ev.buf].claude_restart then
            vim.b[ev.buf].claude_restart = nil
            local cmd = 'claude ' .. table.concat(resume_args(ev.buf), ' ') .. '\r'
            vim.schedule(function()
              pcall(vim.fn.chansend, vim.bo[ev.buf].channel, cmd)
            end)
          end
        elseif msg:match '^token;' then
          -- $CLAUDE_NVIM_TOKEN of the claude in this buffer , for nvim-lua
          vim.b[ev.buf].claude_token = msg:match '^token;(.*)$'
        elseif msg:match '^start;' then
          vim.b[ev.buf].claude_cwd = msg:match '^start;(.*)$'
        end
        vim.cmd.redrawstatus { bang = true }
      end,
    })

    map('n', '<leader>ccc', function()
      M.continue()
    end, { desc = '[C]hat [C]laude [C]ontinue in cwd' })
    map('n', '<leader>cco', function()
      M.start()
    end, { desc = '[C]hat [C]laude [O]pen a new one in cwd' })
    map('n', '<leader>ccr', function()
      M.resume()
    end, { desc = '[C]hat [C]laude [R]esume in cwd' })
    map('n', '<leader>ccs', function()
      M.restart()
    end, { desc = '[C]hat [C]laude re[S]tart this one , same chat' })
  end

  if has_agy then
    map('n', '<leader>cac', function()
      M.continue_agy()
    end, { desc = '[C]hat [A]GY [C]ontinue in cwd' })
    map('n', '<leader>cao', function()
      M.start_agy()
    end, { desc = '[C]hat [A]GY [O]pen a new one in cwd' })
    map('n', '<leader>car', function()
      M.resume_agy()
    end, { desc = '[C]hat [A]GY [R]esume in cwd' })
  end

  -- claude / agy run straight in a terminal (the keymaps here , or
  -- `:terminal claude` / `:terminal agy`) has no shell to go back to , so
  -- exiting leaves a dead "[Process exited 0]" buffer (listed as "(exited)"
  -- in <leader>fc). delete it the way <C-d> in <leader>fc does (M.delete:
  -- alternate buffer , another one , or oil). a non zero exit stays , so the
  -- error can be read. one started under a shell drops back to the shell
  vim.api.nvim_create_autocmd('TermClose', {
    desc = 'Delete a chat terminal buffer when claude or agy quits',
    group = vim.api.nvim_create_augroup('claude_exit', { clear = true }),
    callback = function(ev)
      local chat = vim.b[ev.buf].claude_cwd or vim.b[ev.buf].agy_cwd or direct(ev.buf)
      if not chat or vim.v.event.status ~= 0 then
        return
      end
      -- a <leader>ccs restart starts it again instead
      local restart = vim.b[ev.buf].claude_restart
      vim.b[ev.buf].claude_restart = nil
      -- after TermClose is done , not from inside it
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(ev.buf) then
          return
        end
        if restart then
          relaunch(ev.buf)
        else
          M.delete(ev.buf)
        end
      end)
    end,
  })

  if M.dictate_available() then
    local theme = require 'core.theme.switch'
    theme.on_change(function(colors)
      vim.api.nvim_set_hl(0, 'ClaudeDictateBorder', { fg = colors.pink, bg = 'NONE' })
      vim.api.nvim_set_hl(0, 'ClaudeDictateTitle', { fg = colors.white, bg = 'NONE' })
    end)

    map('n', '<leader>cm', function()
      M.set_main()
    end, { desc = '[C]hat set [M]ain buffer' })
    map('n', '<leader>cl', function()
      M.listen()
    end, { desc = '[C]hat [L]isten (voice dictation)' })
    map('n', '<leader>cx', function()
      M.cancel_listen()
    end, { desc = '[C]hat cancel dictation' })
  end
  map('n', '<leader>fc', M.pick, { desc = '[F]ind [C]hats' })
end

return M
