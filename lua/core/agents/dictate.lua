-- AGENT DICTATION:
-- voice dictation to a chat buffer (<leader>cl / <leader>cx , set up in
-- core/agents). linux only , see M.available. while active , a live
-- helper (ai/bin/nvim_dictate.py) streams dB levels for the statusline
-- meter and phrase transcripts into a scratch buffer. if the target chat is
-- visible in a window , a small auto-growing float (max 15 lines) sits at the
-- bottom of that window without taking focus.
local M = {}

local agents = function()
  return require 'core.agents'
end

local dict = nil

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
  local title = { { ' [' .. dict.target_buf .. '] ' .. icon .. ' ', 'AgentDictateTitle' } }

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
  vim.bo[sbuf].bufhidden = 'wipe'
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
