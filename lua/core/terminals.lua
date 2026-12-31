-- TERMINALS:
-- <leader>ft picks one of the open terminal buffers. agent chat terminals are left
-- out , <leader>fc (core/agents) has those. each row is
--    <bufnr>  <cwd>  [name]  <what runs in it>
-- most recently used first , the current one last and grayed out.
-- :TermName <name> names the current terminal (no name clears it)
--
-- also keeps track of which terminals are in an ssh session (M.ssh) , for the
-- [user@host] in the winbar
local M = {}

-- bumped on each terminal enter , so the picker can sort by last use
local tick = 0

-- show something other than `buf` in window `win`: its alternate buffer , or
-- another listed one , or oil in the cwd when there's no other buffer
function M.leave(win, buf)
  vim.api.nvim_win_call(win, function()
    local alt = vim.fn.bufnr '#'
    if alt <= 0 or alt == buf or not vim.bo[alt].buflisted then
      alt = nil
      for _, b in ipairs(vim.api.nvim_list_bufs()) do
        if b ~= buf and vim.bo[b].buflisted and vim.api.nvim_buf_is_loaded(b) then
          alt = b
          break
        end
      end
    end
    if alt then
      vim.api.nvim_win_set_buf(win, alt)
    elseif not pcall(function()
      require('oil').open(vim.fn.getcwd())
    end) then
      vim.api.nvim_win_set_buf(win, vim.api.nvim_create_buf(true, false))
    end
  end)
end

-- close buffer `buf` (and end its job) without closing nvim or any window:
-- each window showing it switches away from it (M.leave)
function M.delete(buf)
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_buf(win) == buf then
      M.leave(win, buf)
    end
  end
  vim.api.nvim_buf_delete(buf, { force = true })
end

local function read(path)
  local f = io.open(path, 'rb')
  if not f then
    return nil
  end
  local text = f:read '*a'
  f:close()
  return text
end

-- what runs in the terminal right now: the command line of its foreground
-- process group (field 8 of /proc/<shell pid>/stat , tpgid). the shell itself
-- (ex. fish) when it's idle. without /proc (not linux) , the terminal title
local function foreground(buf)
  local pid = vim.b[buf].terminal_job_pid
  local stat = pid and read('/proc/' .. pid .. '/stat')
  -- fields after the ")" closing the process name , which can have spaces
  local after = stat and stat:match '%)%s+(.*)$'
  local tpgid = after and tonumber(vim.split(after, ' ')[6])
  local cmdline = tpgid and tpgid > 0 and read('/proc/' .. tpgid .. '/cmdline')
  if cmdline and cmdline ~= '' then
    local args = vim.split(cmdline:gsub('%z+$', ''), '\0', { plain = true })
    -- program name only , and no "-" of a login shell (-fish)
    args[1] = vim.fs.basename(args[1]):gsub('^%-', '')
    local cmd = table.concat(args, ' ')
    if #cmd > 50 then
      cmd = cmd:sub(1, 49) .. '…'
    end
    return cmd
  end
  local title = vim.b[buf].term_title or ''
  if title ~= '' and not title:match '^term://' then
    return title
  end
  return vim.api.nvim_buf_get_name(buf):match '^term://.-//%d+:(.*)$' or 'terminal'
end

-- the shell's last pwd (notify_nvim , see the statusline) , or the folder the
-- terminal was opened in
local function folder(buf)
  local pwd = vim.b[buf].terminal_pwd
  if pwd and pwd ~= '' then
    return pwd
  end
  local dir = vim.api.nvim_buf_get_name(buf):match '^term://(.-)//' or '?'
  return vim.fn.fnamemodify(dir, ':~')
end

-- sort terminal buffers for a picker: most recently used first and `cur` (the one
-- we're already on) last , so <Enter> right away swaps to the previous one
function M.sort(list, cur)
  table.sort(list, function(a, b)
    if (a == cur) ~= (b == cur) then
      return b == cur
    end
    local ta, tb = vim.b[a].term_last_used or 0, vim.b[b].term_last_used or 0
    if ta ~= tb then
      return ta > tb
    end
    return a > b
  end)
  return list
end

-- a function giving the buffer shown in the current window. call this before
-- opening a picker: its rows are built (and rebuilt on reload) with fzf's own
-- window focused , where the current buffer is fzf's
function M.origin()
  local win = vim.api.nvim_get_current_win()
  return function()
    return vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) or nil
  end
end

-- the listed terminal buffers that aren't agent chats , sorted by M.sort. `cur`
-- defaults to the current buffer. fzf-lua's own terminal is unlisted , so it's out
function M.list(cur)
  local agents = require 'core.agents'
  local skip = {}
  if agents.available() then
    for _, buf in ipairs(agents.instances()) do
      skip[buf] = true
    end
  end
  local list = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if
      vim.api.nvim_buf_is_loaded(buf)
      and vim.bo[buf].buftype == 'terminal'
      and vim.bo[buf].buflisted
      and not skip[buf]
    then
      table.insert(list, buf)
    end
  end
  return M.sort(list, cur or vim.api.nvim_get_current_buf())
end

-- show `buf`: focus a window in this tab that already shows it , else show it
-- in the current window
local function show(buf)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(win) == buf then
      vim.api.nvim_set_current_win(win)
      return
    end
  end
  vim.api.nvim_win_set_buf(0, buf)
end

-- rows with the bufnr and cwd columns lined up , `cur`'s grayed out
local function rows(cur)
  local grey = require('fzf-lua').utils.ansi_codes.grey
  local items, bw, cw = {}, 1, 1
  for _, buf in ipairs(M.list(cur)) do
    local item = { current = buf == cur, buf = tostring(buf), cwd = folder(buf) }
    local done = vim.fn.jobwait({ vim.bo[buf].channel }, 0)[1] ~= -1
    local name = vim.b[buf].term_name
    item.what = (name and name ~= '' and name .. '  ' or '')
      .. (done and '(exited)' or foreground(buf))
    bw = math.max(bw, #item.buf)
    cw = math.max(cw, vim.fn.strdisplaywidth(item.cwd))
    table.insert(items, item)
  end
  local out = {}
  for _, item in ipairs(items) do
    local row = string.rep(' ', bw - #item.buf)
      .. item.buf
      .. '  '
      .. item.cwd
      .. string.rep(' ', cw - vim.fn.strdisplaywidth(item.cwd))
      .. '  '
      .. item.what
    table.insert(out, item.current and grey(row) or row)
  end
  return out
end

-- pick one of the open terminals and show it. <C-d> deletes the picked one
-- (M.delete). same look as the <leader>fc chat picker
function M.pick()
  if #M.list() == 0 then
    vim.notify 'No terminals open'
    return
  end
  -- each row starts with the buffer number
  local function picked(selected)
    local raw = ((selected or {})[1] or ''):gsub('\27%[[%d;]*m', '')
    local buf = tonumber(raw:match '^%s*(%d+)')
    if buf and vim.api.nvim_buf_is_valid(buf) then
      return buf
    end
  end
  local origin = M.origin()
  require('fzf-lua').fzf_exec(function(cb)
    for _, row in ipairs(rows(origin())) do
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
      ['default'] = function(selected)
        local buf = picked(selected)
        if buf then
          show(buf)
        end
      end,
      ['ctrl-d'] = {
        fn = function(selected)
          local buf = picked(selected)
          if buf then
            M.delete(buf)
            vim.notify('Deleted terminal buffer ' .. buf, vim.log.levels.INFO)
          end
        end,
        reload = true,
      },
    },
  })
end

-- "user@host" while terminal `buf` is in an ssh session , else nil
function M.ssh(buf)
  local s = vim.b[buf].term_ssh
  return s and (s.user .. '@' .. s.host) or nil
end

-- the ssh function in shell/nvim.bash and nvim.fish sends OSC 51 "ssh:start;<user>;<host>"
-- and "ssh:exit" (shell/bin/notify_nvim). <host> is the name given to ssh , so the
-- machine's own hostname replaces it if its shell sends one: fish does , with its folder
-- (OSC 7 , file://<hostname>/<folder>). only the first one counts , a second ssh from in
-- there would change the host but not the user
local function on_term_request(buf, seq)
  local user, host = seq:match '^\27%]51;ssh:start;([^;]*);([^;]*)$'
  if user then
    vim.b[buf].term_ssh = { user = user, host = host, from_remote = false }
  elseif seq:match '^\27%]51;ssh:exit' then
    vim.b[buf].term_ssh = nil
  else
    local s = vim.b[buf].term_ssh
    local hostname = s and not s.from_remote and seq:match '^\27%]7;file://([%w._-]+)/'
    if not hostname then
      return
    end
    -- short name , like the prompt shows
    s.host = hostname:match '^[^.]+' or hostname
    s.from_remote = true
    vim.b[buf].term_ssh = s
  end
  require('core.agents').refresh_bars { 'winbar' }
end

function M.setup()
  vim.api.nvim_create_autocmd('TermRequest', {
    desc = 'Track ssh sessions in terminals , for the winbar',
    group = vim.api.nvim_create_augroup('terminals_ssh', { clear = true }),
    callback = function(ev)
      local seq = type(ev.data) == 'table' and ev.data.sequence or vim.v.termrequest
      if type(seq) == 'string' then
        on_term_request(ev.buf, seq)
      end
    end,
  })

  vim.api.nvim_create_autocmd({ 'TermOpen', 'BufEnter' }, {
    desc = 'Remember when each terminal was last used , for <leader>ft',
    group = vim.api.nvim_create_augroup('terminals_last_used', { clear = true }),
    callback = function(ev)
      if vim.bo[ev.buf].buftype == 'terminal' and vim.bo[ev.buf].buflisted then
        tick = tick + 1
        vim.b[ev.buf].term_last_used = tick
      end
    end,
  })

  vim.api.nvim_create_user_command('TermName', function(opts)
    local buf = vim.api.nvim_get_current_buf()
    if vim.bo[buf].buftype ~= 'terminal' then
      vim.notify('Not a terminal', vim.log.levels.WARN)
      return
    end
    vim.b[buf].term_name = opts.args ~= '' and opts.args or nil
  end, { nargs = '?', desc = 'Name the current terminal for <leader>ft (no name clears it)' })

  vim.keymap.set('n', '<leader>ft', M.pick, { desc = '[F]ind [T]erminals' })
end

return M
