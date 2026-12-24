-- AGENT DICTATION:
-- voice dictation to a chat buffer (<leader>cd / cx / cxx , set up in
-- core/agents). linux only , see M.available. while active , a live
-- helper (ai/bin/nvim_dictate.py) streams dB levels for the statusline
-- meter and phrase transcripts into a scratch buffer. if the target chat is
-- visible in a window , a small auto-growing float (max 15 lines) sits at the
-- bottom of that window without taking focus. the scratch buffer is a normal
-- editable one: <leader>cd moves into the float to change the text , and what's
-- in it when <CR> (normal mode , any buffer) sends is what the chat gets
local M = {}

local agents = function()
  return require 'core.agents'
end

local dict = nil
local dict_ns = vim.api.nvim_create_namespace 'agent_dictate'

-- needs whisperd (whisperctl) , PipeWire (pw-record) and python3. auto-detected
-- so machines without whisperd don't get broken keymaps
function M.available()
  if not require('core.platform').is_linux() then
    return false
  end
  local has_whisper = vim.fn.executable 'whisperctl' == 1
    or vim.fn.executable(vim.fn.expand '~/.local/bin/whisperctl') == 1
  return has_whisper and vim.fn.executable 'pw-record' == 1 and vim.fn.executable 'python3' == 1
end

local function refresh_bars(place)
  agents().refresh_bars(place)
end

function M.state()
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

function M.target()
  return dict and dict.target_buf or nil
end

-- for the float's title and the target chat's winbar
function M.icon()
  local state = dict and dict.state
  if state == 'transcribing' then
    return '…'
  elseif state == 'paused' then
    return vim.g.have_nerd_font and '\u{f03e4}' or '(paused)'
  end
  return vim.g.have_nerd_font and '󰍬' or '(mic)'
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
  -- chat not on screen: the window <leader>cd showed the float over , if any
  if not twin and dict.anchor_win and vim.api.nvim_win_is_valid(dict.anchor_win) then
    twin = dict.anchor_win
  end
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
  local title = { { ' [' .. dict.target_buf .. '] ' .. M.icon() .. ' ', 'AgentDictateTitle' } }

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
    vim.wo[dict.float_win].winhighlight = 'FloatBorder:AgentDictateBorder'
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

  -- scroll float to the latest line without stealing focus , unless the
  -- cursor is in it (editing the text)
  if vim.api.nvim_get_current_win() ~= dict.float_win then
    local lcount = vim.api.nvim_buf_line_count(dict.scratch_buf)
    pcall(vim.api.nvim_win_set_cursor, dict.float_win, { lcount, 0 })
  end
  dict.target_win = twin
end

-- the phrase being heard sits at the end of the scratch buffer , from
-- dict.tail_mark on. a new partial replaces only that part , so edits made
-- before it stay. commit keeps the phrase and starts the next one after it
local function set_dict_tail(text, commit)
  if not dict or not vim.api.nvim_buf_is_valid(dict.scratch_buf) then
    return
  end
  local buf = dict.scratch_buf
  local pos = vim.api.nvim_buf_get_extmark_by_id(buf, dict_ns, dict.tail_mark, {})
  local row, col = pos[1], pos[2]
  local function buf_end()
    local last = vim.api.nvim_buf_line_count(buf) - 1
    return last, #(vim.api.nvim_buf_get_lines(buf, last, last + 1, false)[1] or '')
  end
  local last, last_col = buf_end()
  text = vim.trim(text or '')
  local lines = { '' }
  if text ~= '' then
    local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ''
    -- a space after the text before it , unless that ends a line or in a space
    local sep = (col > 0 and line:sub(col, col):match '%S') and ' ' or ''
    lines = vim.split(sep .. text, '\n')
  end
  vim.api.nvim_buf_set_text(buf, row, col, last, last_col, lines)
  -- the mark has right gravity , so text typed at it pushes it on and is kept.
  -- that means it moved past the partial just put in: put it back
  if commit then
    row, col = buf_end()
  end
  vim.api.nvim_buf_set_extmark(buf, dict_ns, row, col, { id = dict.tail_mark })
  update_dict_float()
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
  -- give <CR> back: the global map from before dictation , if there was one
  pcall(vim.keymap.del, 'n', '<CR>')
  if d.saved_cr and not vim.tbl_isempty(d.saved_cr) then
    pcall(vim.fn.mapset, d.saved_cr)
  end
  local was_in = d.float_win and vim.api.nvim_get_current_win() == d.float_win
  if d.float_win and vim.api.nvim_win_is_valid(d.float_win) then
    pcall(vim.api.nvim_win_close, d.float_win, true)
  end
  -- sent while editing in the float: back to where <leader>cd came from
  if was_in then
    vim.cmd.stopinsert()
    if d.prev_win and vim.api.nvim_win_is_valid(d.prev_win) then
      vim.api.nvim_set_current_win(d.prev_win)
    end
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

-- <leader>cd while dictating: into the float to edit the text , and back out
-- on the next press. with the chat not on screen there's no float yet , so it
-- opens over the current window
local function toggle_dict_focus()
  local fwin = dict.float_win
  if fwin and vim.api.nvim_win_is_valid(fwin) and vim.api.nvim_get_current_win() == fwin then
    vim.cmd.stopinsert()
    if dict.prev_win and vim.api.nvim_win_is_valid(dict.prev_win) then
      vim.api.nvim_set_current_win(dict.prev_win)
    else
      vim.cmd.wincmd 'p'
    end
    return
  end
  if not (fwin and vim.api.nvim_win_is_valid(fwin)) then
    dict.anchor_win = vim.api.nvim_get_current_win()
    update_dict_float()
  end
  if dict.float_win and vim.api.nvim_win_is_valid(dict.float_win) then
    dict.prev_win = vim.api.nvim_get_current_win()
    vim.api.nvim_set_current_win(dict.float_win)
  end
end

-- stop listening , finish transcribing , and send what's in the float to the
-- chat. <CR> in normal mode while dictating , from any buffer
function M.send()
  if not dict or dict.state == 'transcribing' then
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
end

-- voice dictation (<leader>cd): starts listening for the current chat buffer
-- (or the main chat buffer if not on one). pressed again while it runs , it
-- moves into the float to edit the text (toggle_dict_focus). <CR> sends
function M.listen()
  if dict then
    toggle_dict_focus()
    return
  end

  if not M.available() then
    vim.notify(
      'Voice dictation needs whisperctl , pw-record and python3 (linux)',
      vim.log.levels.WARN
    )
    return
  end
  local cur = vim.api.nvim_get_current_buf()
  local target = agents().kind(cur) and cur or agents().main()
  if not target then
    vim.notify('No chat buffer open', vim.log.levels.WARN)
    return
  end

  local script = vim.fs.joinpath(vim.fn.stdpath 'config', 'ai', 'bin', 'nvim_dictate.py')
  local sbuf = vim.api.nvim_create_buf(false, true)
  vim.bo[sbuf].buftype = 'nofile'
  -- hide , not wipe: the float closes when the chat leaves the screen , and the
  -- text has to outlive that. cleanup_dict deletes it
  vim.bo[sbuf].bufhidden = 'hide'
  vim.bo[sbuf].swapfile = false
  vim.bo[sbuf].filetype = 'markdown'

  local group = vim.api.nvim_create_augroup('agent_dictate', { clear = true })
  dict = {
    state = 'recording',
    target_db = -48,
    display_db = -48,
    silent = true,
    target_buf = target,
    scratch_buf = sbuf,
    tail_mark = vim.api.nvim_buf_set_extmark(sbuf, dict_ns, 0, 0, {}),
    float_win = nil,
    target_win = nil,
    anchor_win = nil,
    prev_win = nil,
    -- the global normal <CR> map , put back by cleanup_dict
    saved_cr = vim.fn.maparg('<CR>', 'n', false, true),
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

  -- <CR> in normal mode sends , from any buffer. buffer-local <CR> maps (oil ,
  -- quickfix , fugitive) still win in their own buffers
  vim.keymap.set('n', '<CR>', M.send, { desc = 'Send voice dictation' })
  vim.keymap.set('n', '<CR>', M.send, { buffer = sbuf, desc = 'Send voice dictation' })
  -- in the float's insert mode too , <S-CR> for a new line instead
  vim.keymap.set('i', '<CR>', function()
    vim.cmd.stopinsert()
    M.send()
  end, { buffer = sbuf, desc = 'Send voice dictation' })
  vim.keymap.set('i', '<S-CR>', '<CR>', { buffer = sbuf, noremap = true, desc = 'New line' })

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
              if vim.trim(msg.text or '') ~= '' then
                set_dict_tail(msg.text)
              end
            elseif msg.type == 'commit' or msg.type == 'text' then
              set_dict_tail(msg.text, true)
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

-- pause dictation , or resume it. the helper closes the mic while paused , and
-- the text so far stays in the float. <CR> still sends it
local function toggle_pause()
  if dict.state == 'transcribing' or not dict.job then
    return
  end
  local pause = dict.state ~= 'paused'
  dict.state = pause and 'paused' or 'recording'
  dict.target_db, dict.display_db, dict.silent = -48, -48, true
  pcall(vim.fn.chansend, dict.job, pause and 'pause\n' or 'resume\n')
  update_dict_float()
  refresh_bars()
end

-- <leader>cx: pause / resume right away , and cancel if another x comes within
-- timeoutlen (<leader>cxx). that x is a short-lived map in the current buffer , not
-- a real <leader>cxx one: that would make every pause wait for timeoutlen ,
-- and which-key waits for a next key forever when <leader>cx is typed slowly
local disarm_cancel = nil
function M.pause_or_cancel()
  if not dict then
    return
  end
  -- <leader>cx twice in a row: drop the first one's x map before saving x again
  if disarm_cancel then
    disarm_cancel()
  end
  toggle_pause()
  local buf = vim.api.nvim_get_current_buf()
  local saved = vim.fn.maparg('x', 'n', false, true)
  local armed = true
  local function disarm()
    if not armed then
      return
    end
    armed = false
    disarm_cancel = nil
    if not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    pcall(vim.keymap.del, 'n', 'x', { buffer = buf })
    if saved.buffer == 1 then
      vim.api.nvim_buf_call(buf, function()
        vim.fn.mapset(saved)
      end)
    end
  end
  disarm_cancel = disarm
  vim.keymap.set('n', 'x', function()
    disarm()
    M.cancel()
  end, { buffer = buf, nowait = true, desc = 'Cancel voice dictation' })
  vim.defer_fn(disarm, vim.o.timeoutlen)
end

-- cancel active dictation (<leader>cxx) without sending anything
function M.cancel()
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

return M
