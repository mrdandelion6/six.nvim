-- GIT CHECKS:
-- <leader>gl lists the repos I work on often with the state of each whole repo in
-- front: [clean] , [dirty] , [staged] , [conflict] , [merging] , [rebasing] ... plus
-- ↑n (commits not pushed) and ↓n (commits not pulled). each repo is fetched first , so
-- ↑ / ↓ are up to date. <CR> opens the fugitive status (:G) of the picked repo ,
-- <C-r> checks them all again. the rows are grouped by state , clean at the top.
-- the repos come from common_git_checks in .localsettings.json , plus this config's own
-- repo and notes_path. paths that aren't a git repo are left out without a word.
-- <leader>gt is the same picker for the tools I use (common_tool_checks , nothing by
-- default). an entry ending in /* means every repo right inside that folder.
-- see doc/features/local_settings.md#common_git_checks
local M = {}

local platform = require 'core.platform'

-- used when .localsettings.json has no common_git_checks
local defaults = {
  '~/.claude',
  '~/.dotfiles',
  { path = '~/.winfiles', os = 'windows' },
}

-- a fetch that hangs (no network , a remote asking for a password) gives up after this
local fetch_timeout = 15000

-- the two lists: 'repos' (<leader>gl) and 'tools' (<leader>gt)
local lists = {
  repos = { setting = 'common_git_checks', defaults = defaults, title = ' Git Repos ' },
  tools = { setting = 'common_tool_checks', defaults = {}, title = ' Git Tools ' },
}

-- "<folder>/*": the folders right inside <folder> that are git repos , by name
local function repos_in(folder)
  local found = {}
  for name, kind in vim.fs.dir(folder) do
    local dir = folder .. '/' .. name
    if kind == 'directory' and vim.uv.fs_stat(dir .. '/.git') then
      table.insert(found, dir)
    end
  end
  table.sort(found)
  return found
end

-- the paths to check , in order. for 'repos': this config , notes_path , then
-- common_git_checks. for 'tools': common_tool_checks. an entry is a path or
-- { path = ... , os = 'windows' | 'linux' | 'mac' } for one os only
local function paths(which)
  local spec = lists[which or 'repos']
  local settings = vim.g.local_settings or {}
  local list = {}
  if spec == lists.repos then
    table.insert(list, vim.fn.stdpath 'config')
    if type(settings.notes_path) == 'string' and settings.notes_path ~= '' then
      table.insert(list, settings.notes_path)
    end
  end
  local entries = settings[spec.setting]
  if type(entries) ~= 'table' then
    entries = spec.defaults
  end
  for _, entry in ipairs(entries) do
    if type(entry) == 'string' then
      table.insert(list, entry)
    elseif type(entry) == 'table' and type(entry.path) == 'string' then
      if not entry.os or entry.os == platform.platform then
        table.insert(list, entry.path)
      end
    end
  end
  local out = {}
  for _, path in ipairs(list) do
    local folder = path:match '^(.*)/%*$'
    if folder then
      vim.list_extend(out, repos_in(vim.fs.normalize(vim.fn.expand(folder))))
    else
      table.insert(out, vim.fs.normalize(vim.fn.expand(path)))
    end
  end
  return out
end

-- git in `dir` , without asking for anything on a terminal
local function git(dir, args, opts, on_exit)
  local cmd = { 'git', '-C', dir, '--no-optional-locks' }
  vim.list_extend(cmd, args)
  opts = vim.tbl_extend('force', { text = true, env = { GIT_TERMINAL_PROMPT = '0' } }, opts or {})
  local ok = pcall(vim.system, cmd, opts, on_exit)
  if not ok then
    on_exit { code = -1, stdout = '', stderr = '' }
  end
end

-- what the repo is in the middle of , from the files git keeps in its dir
local function operation(gitdir)
  local checks = {
    { 'MERGE_HEAD', 'merging' },
    { 'rebase-merge', 'rebasing' },
    { 'rebase-apply', 'rebasing' },
    { 'CHERRY_PICK_HEAD', 'cherry-picking' },
    { 'REVERT_HEAD', 'reverting' },
    { 'BISECT_LOG', 'bisecting' },
  }
  for _, check in ipairs(checks) do
    if vim.uv.fs_stat(gitdir .. '/' .. check[1]) then
      return check[2]
    end
  end
end

-- `git status --porcelain=v2 --branch` -> branch , ahead / behind and what's changed
local function parse_status(out)
  local s = { branch = '?', staged = false, unstaged = false, conflict = false }
  for line in vim.gsplit(out, '\n', { plain = true }) do
    local head = line:match '^# branch%.head (.+)$'
    local ahead, behind = line:match '^# branch%.ab %+(%d+) %-(%d+)$'
    if head then
      s.branch = head
    elseif line:match '^# branch%.upstream ' then
      s.upstream = true
    elseif ahead then
      s.ahead, s.behind = tonumber(ahead), tonumber(behind)
    elseif line:match '^[12] ' then
      local x, y = line:sub(3, 3), line:sub(4, 4)
      s.staged = s.staged or x ~= '.'
      s.unstaged = s.unstaged or y ~= '.'
    elseif line:match '^u ' then
      s.conflict = true
    elseif line:match '^%? ' then
      s.unstaged = true
    end
  end
  return s
end

-- check one repo: is it one , fetch , then its status. done(nil) when `path` isn't a
-- repo , done(repo) otherwise
local function check(path, done)
  if not vim.uv.fs_stat(path) then
    return done(nil)
  end
  git(path, { 'rev-parse', '--show-toplevel', '--absolute-git-dir' }, nil, function(rev)
    local root, gitdir = (rev.stdout or ''):match '^([^\n]+)\n([^\n]+)'
    if rev.code ~= 0 or not root then
      return done(nil)
    end
    local repo = { root = vim.fs.normalize(root), gitdir = vim.fs.normalize(gitdir) }
    git(path, { 'fetch', '--quiet' }, { timeout = fetch_timeout }, function(fetch)
      repo.fetch_failed = fetch.code ~= 0
      git(path, { 'status', '--porcelain=v2', '--branch' }, nil, function(st)
        if st.code ~= 0 then
          return done(nil)
        end
        repo.status = parse_status(st.stdout or '')
        repo.op = operation(repo.gitdir)
        done(repo)
      end)
    end)
  end)
end

-- the prefix: what the work tree is , then ↑ / ↓. returns the text , its color and
-- how bad it is (1 clean ... 5 conflict or mid merge / rebase) , for the order
local function state(repo)
  local s = repo.status
  local word, color, rank
  if repo.op then
    word, color, rank = repo.op, 'red', 5
  elseif s.conflict then
    word, color, rank = 'conflict', 'red', 5
  elseif s.unstaged then
    word, color, rank = 'dirty', 'yellow', 4
  elseif s.staged then
    word, color, rank = 'staged', 'cyan', 3
  else
    word, color, rank = 'clean', 'green', 1
  end
  local parts = { word }
  if s.branch == '(detached)' then
    table.insert(parts, 'detached')
  elseif not s.upstream then
    table.insert(parts, 'no upstream')
  else
    if (s.ahead or 0) > 0 then
      table.insert(parts, '↑' .. s.ahead)
    end
    if (s.behind or 0) > 0 then
      table.insert(parts, '↓' .. s.behind)
    end
  end
  -- clean but ↑ / ↓ , no upstream or detached
  if color == 'green' and #parts > 1 then
    color, rank = 'yellow', 2
  end
  return '[' .. table.concat(parts, ' ') .. ']', color, rank
end

-- the rows , each one plain (for widths and to find the picked repo) and colored.
-- grouped by state , worst first: fzf shows the first row at the bottom by the
-- prompt , so clean repos end up at the top and the cursor starts on the worst one.
-- each group reads top to bottom in the order of the paths
local function rows(repos)
  local items, w = {}, { 0, 0, 0 }
  for i, repo in ipairs(repos) do
    local prefix, color, rank = state(repo)
    local item = {
      repo = repo,
      color = color,
      rank = rank,
      index = i,
      cols = {
        prefix,
        vim.fs.basename(repo.root),
        repo.status.branch,
        vim.fn.fnamemodify(repo.root, ':~'),
      },
    }
    for i = 1, 3 do
      w[i] = math.max(w[i], vim.fn.strdisplaywidth(item.cols[i]))
    end
    table.insert(items, item)
  end
  table.sort(items, function(a, b)
    if a.rank ~= b.rank then
      return a.rank > b.rank
    end
    return a.index > b.index
  end)
  local ansi = require('fzf-lua').utils.ansi_codes
  for _, item in ipairs(items) do
    local plain, colored = {}, {}
    for i, col in ipairs(item.cols) do
      local pad = i < 4 and string.rep(' ', w[i] - vim.fn.strdisplaywidth(col)) or ''
      plain[i] = col .. pad
      if i == 1 then
        colored[i] = ansi[item.color](col) .. pad
      elseif i == 3 then
        colored[i] = ansi.magenta(col) .. pad
      elseif i == 4 then
        colored[i] = ansi.grey(col)
      else
        colored[i] = col .. pad
      end
    end
    item.plain = table.concat(plain, '  ')
    item.line = table.concat(colored, '  ')
    if item.repo.fetch_failed then
      item.plain = item.plain .. '  fetch failed'
      item.line = item.line .. '  ' .. ansi.red 'fetch failed'
    end
  end
  return items
end

-- the fugitive status of the repo with this git dir , the same as :G there. fugitive
-- takes the repo from FugitiveGitDir() , which gives g:fugitive_event first when it's set
local function open(gitdir)
  require('lazy').load { plugins = { 'vim-fugitive' } }
  vim.g.fugitive_event = gitdir
  local ok, err = pcall(vim.cmd.G)
  vim.g.fugitive_event = nil
  if not ok then
    vim.notify(tostring(err), vim.log.levels.ERROR)
  end
end

local hint = '\n<C-r> check again (fetches every repo)'

-- a free port on this machine for fzf's --listen , so the header can be changed from here
local function free_port()
  local tcp = vim.uv.new_tcp()
  if not tcp then
    return
  end
  local port
  if tcp:bind('127.0.0.1', 0) then
    port = (tcp:getsockname() or {}).port
  end
  tcp:close()
  return port
end

-- sends an action to the fzf listening on `port` , ex. 'change-header:...'.
-- on_fail() when fzf isn't there (closed , or not listening yet)
local function send(port, action, on_fail)
  local tcp = vim.uv.new_tcp()
  if not tcp then
    return
  end
  tcp:connect('127.0.0.1', port, function(err)
    if err then
      tcp:close()
      return on_fail and on_fail()
    end
    tcp:write(
      ('POST / HTTP/1.1\r\nHost: localhost\r\nContent-Length: %d\r\nConnection: close\r\n\r\n%s'):format(
        #action,
        action
      ),
      function()
        tcp:read_start(function(_, data)
          if not data and not tcp:is_closing() then
            tcp:close()
          end
        end)
      end
    )
  end)
end

-- while the repos are checked the header says fetching , in lime with the dots going
-- 1 , 2 , 3 , then it goes back to the hint. returns the function that stops it.
-- only the newest check (<C-r> while one is still going starts another) touches the header
local generation = 0
local function fetching(port)
  if not port then
    return function() end
  end
  generation = generation + 1
  local gen = generation
  local frames = {}
  for i = 1, 3 do
    frames[i] = 'change-header:\n'
      .. require('fzf-lua').utils.ansi_from_rgb('#a6e22e', 'fetching' .. string.rep('.', i))
  end
  local timer = assert(vim.uv.new_timer())
  local frame, misses = 0, 0
  local function stop()
    if not timer:is_closing() then
      timer:stop()
      timer:close()
    end
  end
  timer:start(0, 400, function()
    if gen ~= generation then
      return vim.schedule(stop)
    end
    frame = frame % 3 + 1
    send(port, frames[frame], function()
      -- fzf is gone (the picker was closed) , no need to keep going
      misses = misses + 1
      if misses >= 5 then
        vim.schedule(stop)
      end
    end)
  end)
  return function()
    stop()
    if gen == generation then
      send(port, 'change-header:' .. hint)
    end
  end
end

-- `which`: 'repos' (default , <leader>gl) or 'tools' (<leader>gt)
function M.pick(which)
  which = which or 'repos'
  -- the rows of the last listing , by their plain text , to find the picked repo
  local by_line = {}
  local port = free_port()
  require('fzf-lua').fzf_exec(function(cb)
    local list = paths(which)
    local results, pending = {}, #list
    local done_fetching = fetching(port)
    -- once every repo is checked , list them in order. a repo found twice (a path
    -- inside another one) shows once
    local function finish()
      local repos, seen = {}, {}
      for i = 1, #list do
        local repo = results[i]
        if repo and not seen[repo.root] then
          seen[repo.root] = true
          table.insert(repos, repo)
        end
      end
      by_line = {}
      for _, item in ipairs(rows(repos)) do
        by_line[item.plain] = item.repo
        cb(item.line)
      end
      cb()
      done_fetching()
    end
    if pending == 0 then
      done_fetching()
      return cb()
    end
    for i, path in ipairs(list) do
      check(path, function(repo)
        vim.schedule(function()
          results[i] = repo or false
          pending = pending - 1
          if pending == 0 then
            finish()
          end
        end)
      end)
    end
  end, {
    prompt = '> ',
    winopts = { title = lists[which].title, height = 0.4, width = 0.7 },
    previewer = false,
    headers = false,
    fzf_opts = {
      ['--no-sort'] = true,
      ['--header'] = port and '\n' or hint,
      ['--listen'] = port and ('127.0.0.1:' .. port) or nil,
    },
    fzf_colors = { ['header'] = { 'fg', 'Comment' } },
    actions = {
      ['default'] = function(selected)
        -- without color codes , in case fzf gives the line back with them
        local line = ((selected or {})[1] or ''):gsub('\27%[[%d;]*m', '')
        local repo = by_line[line]
        if repo then
          open(repo.gitdir)
        end
      end,
      ['ctrl-r'] = { fn = function() end, reload = true },
    },
  })
end

return M
