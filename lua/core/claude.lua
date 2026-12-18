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

-- pick one of the open chat instances and show it in the current window.
-- <C-d> deletes the picked one (M.delete)
function M.pick()
  if #M.instances() == 0 then
    vim.notify 'No chats open'
    return
  end
  local by_row = {}
  local function rows()
    by_row = {}
    local items, tw, bw, fw = {}, 1, 1, 1
    for _, buf in ipairs(M.instances()) do
      local kind = agent_kind(buf) or 'claude'
      local tag, colored_tag = agent_tag(kind)
      local title = vim.b[buf].term_title or ''
      if title == '' or title:match '^term://' then
        title = kind
      end
      local done = vim.fn.jobwait({ vim.bo[buf].channel }, 0)[1] ~= -1
      local item = {
        buf = buf,
        tag = tag,
        colored_tag = colored_tag,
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
      by_row[vim.trim(item.tag .. tail)] = item.buf
      table.insert(out, item.colored_tag .. tail)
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
  -- grayed out <C-d> hint as fzf's header , like the <leader>ss session picker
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
      ['--header'] = '\n<C-d> delete buffer',
    },
    fzf_colors = { ['header'] = { 'fg', 'Comment' } },
    actions = {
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
    },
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

  map('n', '<leader>fc', M.pick, { desc = '[F]ind [C]hats' })
end

return M
