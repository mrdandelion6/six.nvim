-- CLAUDE CODE:
-- claude code instances in terminal buffers. everything here is behind
-- M.available() , so on a machine without the `claude` executable no keymap ,
-- autocmd or skill link is made.
-- the instances started here know they're inside this nvim: their system prompt
-- says so , $CLAUDE_NVIM_BUF is their own terminal buffer , and the `nvim`
-- skill (claude/skills/nvim , linked into ~/.claude/skills by core/links.lua) shows them how to
-- drive it through $NVIM. see doc/features/claude.md
local M = {}

local marked = require 'core.marked_paths'

function M.available()
  return vim.fn.executable 'claude' == 1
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

-- true if process `pid` or one under it is claude. a few levels deep , for
-- claude started by hand in a :terminal (its shell , then claude)
local function runs_claude(pid, depth)
  depth = depth or 0
  local ok, proc = pcall(vim.api.nvim_get_proc, pid)
  if ok and type(proc) == 'table' and (proc.name or ''):match '^claude' then
    return true
  end
  if depth >= 3 then
    return false
  end
  local ok_kids, kids = pcall(vim.api.nvim_get_proc_children, pid)
  for _, kid in ipairs(ok_kids and kids or {}) do
    if runs_claude(kid, depth + 1) then
      return true
    end
  end
  return false
end

-- the folder claude runs in: where it was started from here , or the shell's
-- last pwd (notify_nvim) , or the folder the terminal was opened in
function M.folder(buf)
  local dir = vim.b[buf].claude_cwd
  if not dir and vim.b[buf].terminal_pwd and vim.b[buf].terminal_pwd ~= '' then
    dir = vim.b[buf].terminal_pwd
  end
  dir = dir or vim.api.nvim_buf_get_name(buf):match '^term://(.-)//' or '?'
  return vim.fn.fnamemodify(dir, ':~')
end

-- the claude terminal buffers , oldest first: the ones started here (even
-- after claude exits) , and any other terminal that runs claude right now
function M.instances()
  local list = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == 'terminal' then
      local pid = vim.b[buf].terminal_job_pid
      if vim.b[buf].claude_cwd or (pid and runs_claude(pid)) then
        table.insert(list, buf)
      end
    end
  end
  return list
end

-- start claude in `opts.cwd` (default: the cwd) with `opts.args` , in a new
-- terminal buffer shown in the current window
function M.start(opts)
  opts = opts or {}
  local cwd = marked.normalize(opts.cwd or vim.g.start_dir or vim.fn.getcwd())
  if vim.fn.isdirectory(cwd) == 0 then
    vim.notify('Not a folder: ' .. cwd, vim.log.levels.WARN)
    return
  end
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_win_set_buf(0, buf)
  local cmd = { 'claude', '--append-system-prompt', system_prompt(buf) }
  vim.list_extend(cmd, opts.args or {})
  -- term = true runs it in the current buffer (the new one)
  local job = vim.fn.jobstart(cmd, {
    term = true,
    cwd = cwd,
    env = { NVIM = vim.v.servername, CLAUDE_NVIM_BUF = tostring(buf) },
  })
  if job <= 0 then
    vim.notify('Could not start claude', vim.log.levels.ERROR)
    return
  end
  vim.b[buf].claude_cwd = cwd
  vim.cmd.startinsert()
end

-- claude's own session picker , for the sessions started in `cwd`
function M.resume(cwd)
  M.start { cwd = cwd, args = { '--resume' } }
end

-- the last session started in `cwd` , no picker
function M.continue(cwd)
  M.start { cwd = cwd, args = { '--continue' } }
end

-- close claude buffer `buf` (and end claude in it) without closing nvim or
-- any window. the same as <leader>ft's <C-d> , see core/terminals.lua
function M.delete(buf)
  require('core.terminals').delete(buf)
end

-- pick one of the open instances and show it in the current window.
-- <C-d> deletes the picked one (M.delete)
function M.pick()
  if #M.instances() == 0 then
    vim.notify 'No claude instances open'
    return
  end
  local function label(buf)
    -- claude sets the terminal title to what the chat is about
    local title = vim.b[buf].term_title or ''
    if title == '' or title:match '^term://' then
      title = 'claude'
    end
    local done = vim.fn.jobwait({ vim.bo[buf].channel }, 0)[1] ~= -1
    return string.format(
      '%d  %s  %s%s',
      buf,
      M.folder(buf),
      title,
      done and '  (exited)' or ''
    )
  end
  -- each row starts with the buffer number
  local function picked(selected)
    local buf = tonumber(((selected or {})[1] or ''):match '^%s*(%d+)')
    if buf and vim.api.nvim_buf_is_valid(buf) then
      return buf
    end
  end
  -- grayed out <C-d> hint as fzf's header , like the <leader>ss session picker
  require('fzf-lua').fzf_exec(function(cb)
    for _, buf in ipairs(M.instances()) do
      cb(label(buf))
    end
    cb()
  end, {
    prompt = '> ',
    winopts = { title = ' Claude ', height = 0.4, width = 0.6 },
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
            M.delete(buf)
            vim.notify('Deleted claude buffer ' .. buf, vim.log.levels.INFO)
          end
        end,
        reload = true,
      },
    },
  })
end

function M.setup()
  if not M.available() then
    return
  end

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
      elseif msg:match '^token;' then
        -- $CLAUDE_NVIM_TOKEN of the claude in this buffer , for nvim-lua
        vim.b[ev.buf].claude_token = msg:match '^token;(.*)$'
      elseif msg:match '^start;' then
        vim.b[ev.buf].claude_cwd = msg:match '^start;(.*)$'
      end
      vim.cmd.redrawstatus { bang = true }
    end,
  })

  -- claude run straight in a terminal (the keymaps here , or `:terminal claude`)
  -- has no shell to go back to , so /exit leaves a dead "[Process exited 0]"
  -- buffer (listed as "(exited)" in <leader>fc). delete it the way <C-d> in
  -- <leader>fc does (M.delete: alternate buffer , another one , or oil).
  -- a non zero exit stays , so the error can be read. claude under a shell
  -- drops back to the shell , that one is left alone
  vim.api.nvim_create_autocmd('TermClose', {
    desc = 'Delete a claude terminal buffer when claude quits',
    group = vim.api.nvim_create_augroup('claude_exit', { clear = true }),
    callback = function(ev)
      local cmd = vim.api.nvim_buf_get_name(ev.buf):match '^term://.-//%d+:(.*)$' or ''
      local claude = vim.b[ev.buf].claude_cwd or vim.fs.basename(vim.split(cmd, ' ')[1]):match '^claude'
      if not claude or vim.v.event.status ~= 0 then
        return
      end
      -- after TermClose is done , not from inside it
      vim.schedule(function()
        if vim.api.nvim_buf_is_valid(ev.buf) then
          M.delete(ev.buf)
        end
      end)
    end,
  })

  local map = vim.keymap.set
  map('n', '<leader>cc', function()
    M.continue()
  end, { desc = '[C]laude [C]ontinue in cwd' })
  map('n', '<leader>co', function()
    M.start()
  end, { desc = '[C]laude [O]pen a new one in cwd' })
  map('n', '<leader>cr', function()
    M.resume()
  end, { desc = '[C]laude [R]esume in cwd' })
  map('n', '<leader>fc', M.pick, { desc = '[F]ind [C]laude ones open' })
end

return M
