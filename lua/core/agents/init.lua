-- AGENTS:
-- coding agent chats (claude code , antigravity's agy , see core/agents/clis.lua)
-- in terminal buffers. everything here is behind M.available() , so on a
-- machine with none of the CLIs installed no keymap , autocmd or skill link is
-- made. the chats started here know they're inside this nvim: claude's system
-- prompt says so , $NVIM_AGENT_BUF is their own terminal buffer , and the `nvim`
-- skill (ai/skills/nvim , linked into ~/.ai/skills by core/links.lua) shows them
-- how to drive it through $NVIM. voice dictation is in core/agents/dictate.lua.
-- see doc/features/agents.md
local M = {}

local marked = require 'core.marked_paths'
local clis = require 'core.agents.clis'
local dictate = require 'core.agents.dictate'

-- true if any agent CLI is installed
function M.available()
  return #clis.available() > 0
end

-- true if the CLI `name` ('claude' , 'agy') is installed
function M.installed(name)
  return clis.installed(name)
end

-- ~/.claude , or wherever $CLAUDE_CONFIG_DIR moves it
local function claude_dir()
  local dir = vim.env.CLAUDE_CONFIG_DIR
  if dir == nil or dir == '' then
    dir = vim.fs.joinpath(vim.fn.expand '~', '.claude')
  end
  return dir
end

-- added to each chat's system prompt (for CLIs that take one) , so it knows the
-- setup from the start. the text is in the skill folder , so the shell wrapper
-- (shell/bin/nvim_agent) can read the same file
local function system_prompt(buf)
  local file = vim.fs.joinpath(vim.fn.stdpath 'config', 'ai', 'skills', 'nvim', 'system_prompt.md')
  local ok, lines = pcall(vim.fn.readfile, file)
  local text = ok and vim.trim(table.concat(lines, ' ')) or ''
  return text .. ' Your terminal buffer is ' .. buf .. ' ($NVIM_AGENT_BUF).'
end

-- the CLI name if process `pid` or one under it is an agent CLI. a few
-- levels deep , for chats started by hand in a :terminal (shell , then cli)
local function runs_agent(pid, depth)
  depth = depth or 0
  local ok, proc = pcall(vim.api.nvim_get_proc, pid)
  if ok and type(proc) == 'table' then
    local name = clis.from_proc(proc.name)
    if name then
      return name
    end
  end
  if depth >= 3 then
    return nil
  end
  local ok_kids, kids = pcall(vim.api.nvim_get_proc_children, pid)
  for _, kid in ipairs(ok_kids and kids or {}) do
    local name = runs_agent(kid, depth + 1)
    if name then
      return name
    end
  end
  return nil
end

-- the agent CLI's name ('claude' , 'agy') , or nil , for a terminal buffer
function M.kind(buf)
  if not (vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == 'terminal') then
    return nil
  end
  if vim.b[buf].agent_cwd and vim.b[buf].agent then
    return vim.b[buf].agent
  end
  local pid = vim.b[buf].terminal_job_pid
  return pid and runs_agent(pid) or nil
end

-- the folder the agent runs in: where it was started from here , or the
-- shell's last pwd (notify_nvim) , or the folder the terminal was opened in
local function cwd(buf)
  local dir = vim.b[buf].agent_cwd
  if not dir and vim.b[buf].terminal_pwd and vim.b[buf].terminal_pwd ~= '' then
    dir = vim.b[buf].terminal_pwd
  end
  return dir or vim.api.nvim_buf_get_name(buf):match '^term://(.-)//'
end

function M.folder(buf)
  return vim.fn.fnamemodify(cwd(buf) or '?', ':~')
end

-- the agent terminal buffers , oldest first: the ones started here (even after
-- the agent exits) , and any other terminal running an agent CLI
function M.instances()
  local list = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if M.kind(buf) then
      table.insert(list, buf)
    end
  end
  return list
end

-- start CLI `name` in `opts.cwd` (default: the cwd) with `opts.args` , in a new
-- terminal buffer shown in window `opts.win` (default: the current one , false:
-- none). returns the buffer
function M.start(name, opts)
  opts = opts or {}
  local cli = clis.get(name)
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
  local cmd = { cli.exe }
  if cli.prompt_flag then
    vim.list_extend(cmd, { cli.prompt_flag, system_prompt(buf) })
  end
  vim.list_extend(cmd, opts.args or {})
  -- term = true runs it in the current buffer , so make the new one current for it
  local job = vim.api.nvim_buf_call(buf, function()
    return vim.fn.jobstart(cmd, {
      term = true,
      cwd = dir,
      env = { NVIM = vim.v.servername, NVIM_AGENT_BUF = tostring(buf) },
    })
  end)
  if job <= 0 then
    vim.notify('Could not start ' .. cli.exe, vim.log.levels.ERROR)
    return
  end
  vim.b[buf].agent = name
  vim.b[buf].agent_cwd = dir
  if not (vim.g.agent_main_buf and M.kind(vim.g.agent_main_buf)) then
    vim.g.agent_main_buf = buf
  end
  if win == vim.api.nvim_get_current_win() then
    vim.cmd.startinsert()
  end
  return buf
end

-- type `cmd` into the new chat in `buf` once the text `ready` shows up. never
-- blind: a new folder's trust prompt would take the <CR> as a yes
local function type_when_ready(buf, ready, cmd)
  local chan = vim.bo[buf].channel
  local tries = 0
  local function check()
    if not vim.api.nvim_buf_is_valid(buf) or vim.fn.jobwait({ chan }, 0)[1] ~= -1 then
      return
    end
    local text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), '\n')
    if text:find(ready, 1, true) then
      pcall(vim.fn.chansend, chan, cmd)
      vim.defer_fn(function()
        pcall(vim.fn.chansend, chan, '\r')
      end, 150)
      return
    end
    tries = tries + 1
    if tries < 300 then
      vim.defer_fn(check, 100)
    else
      vim.notify('Chat not ready , type ' .. cmd .. ' yourself', vim.log.levels.WARN)
    end
  end
  check()
end

-- the CLI's own session picker. claude's lists the sessions started in `cwd` ,
-- agy's all of them
function M.resume(name, cwd)
  local cli = clis.get(name)
  local buf = M.start(name, { cwd = cwd, args = cli.resume })
  if buf and cli.resume_cmd then
    type_when_ready(buf, cli.ready, cli.resume_cmd)
  end
end

-- the last session started in `cwd` , no picker
function M.continue(name, cwd)
  M.start(name, { cwd = cwd, args = clis.get(name).continue })
end

-- close agent buffer `buf` (and end the agent in it) without closing nvim or
-- any window. the same as <leader>ft's <C-d> , see core/terminals.lua
function M.delete(buf)
  require('core.terminals').delete(buf)
end

-- the agent CLI's name if it runs straight in the terminal of `buf` , not under
-- a shell
local function direct(buf)
  local cmd = vim.api.nvim_buf_get_name(buf):match '^term://.-//%d+:(.*)$' or ''
  return clis.from_proc(vim.fs.basename(vim.split(cmd, ' ')[1]))
end

-- the session the CLI printed when it quit , ex. "claude --resume <id>"
local function session_id(buf, cli)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  for i = #lines, 1, -1 do
    local id = lines[i]:match(cli.session_pat)
    if id then
      return id
    end
  end
end

-- the args that bring back the session CLI `name` in `buf` just quit. --continue
-- (the cwd's last chat) if it printed no id , ex. an empty chat
local function resume_args(buf, name)
  local cli = clis.get(name)
  local id = session_id(buf, cli)
  return id and { cli.session_flag, id } or cli.continue
end

-- the agent in buffer `old` quit for a restart: start it again in a new buffer ,
-- shown in every window `old` was in , then drop `old`
local function relaunch(old, name)
  local wins = vim.fn.win_findbuf(old)
  local cur = vim.api.nvim_get_current_win()
  local first = vim.list_contains(wins, cur) and cur or wins[1] or false
  local buf = M.start(name, { cwd = cwd(old), args = resume_args(old, name), win = first })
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
  local file = vim.fs.joinpath(claude_dir(), 'settings.json')
  local ok, settings = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(file), '\n'))
  end)
  return ok and type(settings) == 'table' and settings.editorMode == 'vim'
end

-- restart the agent in buffer `buf` (default: the current one) , like /exit and
-- then `claude --resume <id>` by hand. it clears what's typed in its input
-- (claude in vim mode: <Esc> ggdG , else <C-u>) and types /exit. the TermClose (run
-- straight in the terminal) or "agent:exit" (under a shell) autocmd
-- in M.setup does the rest. picks up changed settings , skills , mcp servers ...
function M.restart(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  local name = M.kind(buf)
  if not name then
    vim.notify('Not a chat buffer', vim.log.levels.WARN)
    return
  end
  local chan = vim.bo[buf].channel
  if vim.fn.jobwait({ chan }, 0)[1] ~= -1 then
    vim.notify('The chat already quit in this buffer', vim.log.levels.WARN)
    return
  end
  local stamp = vim.uv.hrtime()
  vim.b[buf].agent_restart = stamp
  -- each step waits a bit. <Esc> waits longer , or claude reads it and the next
  -- key as one alt key (150ms wasn't enough)
  local steps = name == 'claude' and vim_mode() and { '\27', 'ggdGi', '/exit', '\r' }
    or { clis.get(name).clear, '/exit', '\r' }
  local wait = 0
  for _, keys in ipairs(steps) do
    vim.defer_fn(function()
      pcall(vim.fn.chansend, chan, keys)
    end, wait)
    wait = wait + (keys == '\27' and 500 or 150)
  end
  -- it didn't quit (ex. a prompt took the keys): a later /exit is a plain one
  vim.defer_fn(function()
    if vim.api.nvim_buf_is_valid(buf) and vim.b[buf].agent_restart == stamp then
      vim.b[buf].agent_restart = nil
      vim.notify(clis.get(name).exe .. ' did not quit , no restart', vim.log.levels.WARN)
    end
  end, 15000)
end

local function rgb(c, text)
  return string.format('\27[38;2;%d;%d;%dm%s\27[0m', c[1], c[2], c[3], text)
end

local function has_icon_font()
  return vim.fn.filereadable(vim.fn.expand '~/.local/share/fonts/SixNvimIcons.ttf') == 1
end

-- icons for <leader>fc rows (custom SixNvimIcons color font , falling back to
-- nerd font glyphs , then text tags)
local function agent_tag(kind)
  local cli = clis.get(kind) or clis.get 'claude'
  if has_icon_font() then
    -- custom color bitmap glyphs in ~/.local/share/fonts/SixNvimIcons.ttf
    return cli.icon_font, cli.icon_font
  end
  if vim.g.have_nerd_font then
    return cli.nerd_icon, rgb(cli.color, cli.nerd_icon)
  end
  return cli.text_tag, rgb(cli.color, cli.text_tag)
end

-- the "main" chat buffer , targeted by <leader>cd when the cursor isn't on a
-- chat buffer. defaults to the first open chat
function M.main()
  local buf = vim.g.agent_main_buf
  if buf and M.kind(buf) then
    return buf
  end
  local first = M.instances()[1]
  vim.g.agent_main_buf = first
  return first
end

function M.refresh_bars(place)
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
  if not M.kind(buf) then
    vim.notify('Not a chat buffer', vim.log.levels.WARN)
    return
  end
  vim.g.agent_main_buf = buf
  vim.notify('Main chat: [' .. buf .. '] ' .. M.folder(buf), vim.log.levels.INFO)
  M.refresh_bars()
end

-- pick one of the open chat instances and show it in the current window. most
-- recently used first , the current one last and grayed out (like <leader>ft).
-- <C-d> deletes the picked one (M.delete) , <C-s> sets it as main (when dictation is available)
function M.pick()
  if #M.instances() == 0 then
    vim.notify 'No chats open'
    return
  end
  local has_dictate = dictate.available()
  local terminals = require 'core.terminals'
  local grey = require('fzf-lua').utils.ansi_codes.grey
  local origin = terminals.origin()
  local by_row = {}
  local function rows()
    by_row = {}
    local cur = origin()
    local cur_main = has_dictate and M.main() or nil
    local items, tw, bw, fw = {}, 1, 1, 1
    for _, buf in ipairs(terminals.sort(M.instances(), cur)) do
      local kind = M.kind(buf) or 'claude'
      local tag, colored_tag = agent_tag(kind)
      local is_main = has_dictate and buf == cur_main
      local mark = is_main and (vim.g.have_nerd_font and '★' or '*') or ' '
      local colored_mark = is_main and rgb({ 250, 204, 21 }, mark) or ' '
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
      local row = item.buf == cur and grey(item.tag .. tail) or item.colored_tag .. tail
      table.insert(out, colored_prefix .. row)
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
          local kind = M.kind(buf) or 'claude'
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

-- the shell wrapper (shell/bin/nvim_agent) sends OSC 51 "agent:token;<token>"
-- and "agent:start;<cli>;<pwd>" before the agent runs , and "agent:exit" after
-- it quits. agent_cwd marks the terminal as an agent one for <leader>fc and the
-- statusline's (claude) / (agy) label
local function on_wrapper_osc(ev)
  local seq = type(ev.data) == 'table' and ev.data.sequence or vim.v.termrequest
  local msg = type(seq) == 'string' and seq:match '^\27%]51;agent:(.*)$'
  if not msg then
    return
  end
  local b = vim.b[ev.buf]
  if msg == 'exit' then
    local name = b.agent
    b.agent_cwd = nil
    b.agent_token = nil
    -- a <leader>cs restart: run the CLI again in the same shell
    if b.agent_restart then
      b.agent_restart = nil
      local cli = clis.get(name)
      if cli then
        local cmd = cli.exe .. ' ' .. table.concat(resume_args(ev.buf, name), ' ') .. '\r'
        vim.schedule(function()
          pcall(vim.fn.chansend, vim.bo[ev.buf].channel, cmd)
        end)
      end
    end
  elseif msg:match '^token;' then
    -- $NVIM_AGENT_TOKEN of the agent in this buffer , for the nvim skill's nvim-lua
    b.agent_token = msg:match '^token;(.*)$'
  elseif msg:match '^start;' then
    local name, dir = msg:match '^start;([^;]*);(.*)$'
    if name and clis.get(name) then
      b.agent = name
      b.agent_cwd = dir
    end
  end
  vim.cmd.redrawstatus { bang = true }
end

function M.setup()
  if not M.available() then
    return
  end

  vim.api.nvim_create_autocmd('TermRequest', {
    desc = 'Track agents started from a shell in a terminal',
    group = vim.api.nvim_create_augroup('agent_wrapper', { clear = true }),
    callback = on_wrapper_osc,
  })

  -- <leader>c<key>c / o / r for each installed CLI (key: c claude , a agy)
  local map = vim.keymap.set
  for _, name in ipairs(clis.available()) do
    local cli = clis.get(name)
    local lhs = '<leader>c' .. cli.key
    local what = '[C]hat ' .. cli.desc_name
    map('n', lhs .. 'c', function()
      M.continue(name)
    end, { desc = what .. ' [C]ontinue in cwd' })
    map('n', lhs .. 'o', function()
      M.start(name)
    end, { desc = what .. ' [O]pen a new one in cwd' })
    map('n', lhs .. 'r', function()
      M.resume(name)
    end, { desc = what .. ' [R]esume in cwd' })
  end
  map('n', '<leader>cs', function()
    M.restart()
  end, { desc = '[C]hat re[S]tart this one , same chat' })

  -- an agent run straight in a terminal (the keymaps here , or
  -- `:terminal claude` / `:terminal agy`) has no shell to go back to , so
  -- exiting leaves a dead "[Process exited 0]" buffer (listed as "(exited)"
  -- in <leader>fc). delete it the way <C-d> in <leader>fc does (M.delete:
  -- alternate buffer , another one , or oil). a non zero exit stays , so the
  -- error can be read. one started under a shell drops back to the shell
  vim.api.nvim_create_autocmd('TermClose', {
    desc = 'Delete a chat terminal buffer when its agent quits',
    group = vim.api.nvim_create_augroup('agent_exit', { clear = true }),
    callback = function(ev)
      -- a plain `:terminal` shell that exits with 0 is already deleted here ,
      -- by nvim's own TermClose autocmd that runs before this one
      if not vim.api.nvim_buf_is_valid(ev.buf) then
        return
      end
      local chat = vim.b[ev.buf].agent_cwd or direct(ev.buf)
      local name = vim.b[ev.buf].agent or direct(ev.buf)
      if not chat or vim.v.event.status ~= 0 then
        return
      end
      -- a <leader>cs restart starts it again instead
      local restart = vim.b[ev.buf].agent_restart
      vim.b[ev.buf].agent_restart = nil
      -- after TermClose is done , not from inside it
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(ev.buf) then
          return
        end
        if restart then
          relaunch(ev.buf, name)
        else
          M.delete(ev.buf)
        end
      end)
    end,
  })

  if dictate.available() then
    local theme = require 'core.theme.switch'
    theme.on_change(function(colors)
      vim.api.nvim_set_hl(0, 'AgentDictateBorder', { fg = colors.pink, bg = 'NONE' })
      vim.api.nvim_set_hl(0, 'AgentDictateTitle', { fg = colors.white, bg = 'NONE' })
    end)

    map('n', '<leader>cm', function()
      M.set_main()
    end, { desc = '[C]hat set [M]ain buffer' })
    map('n', '<leader>cd', function()
      dictate.listen()
    end, { desc = '[C]hat [D]ictate (voice) , again to edit it' })
    map('n', '<leader>cx', function()
      dictate.pause_or_cancel()
    end, { desc = '[C]hat pause / resume dictation , xx cancels' })
  end
  map('n', '<leader>fc', M.pick, { desc = '[F]ind [C]hats' })
end

return M
