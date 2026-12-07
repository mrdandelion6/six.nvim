-- LINKS:
-- files and folders from this repo that other programs read from their own
-- folders (ex. the nvim skill in ~/.claude/skills). they're linked there on
-- startup , so they're tracked in this repo only (the other repos gitignore
-- them). each folder lists its own links in <folder>/link.lua (shell/ , claude/) ,
-- which also runs by hand or from install/bootstrap: nvim -l shell/link.lua.
-- something already in a link's place is never replaced , and a link whose
-- program isn't set up (ex. no ~/.config/fish) isn't made. you get a warning
-- instead , and :SuppressLinkWarning <group>/<id> hides it for good.
-- suppressions are saved in .localsettings.json:
--   "suppress_link_warnings": { "claude": ["skills/nvim"] }
-- a group's list can hold "*" to hide all of that group's warnings
local M = {}

-- true when run from a <folder>/link.lua script (nvim -l) instead of on startup:
-- warnings and what got linked are printed instead of shown in nvim
M.script = false

-- the folders with a link.lua , in the order they're linked
local folders = { 'shell', 'claude' }

local warned = {} -- 'group/id' of every warning shown , for completion

local settings_path = vim.fn.stdpath 'config' .. '/.localsettings.json'

local function suppressed(group, id)
  local all = vim.g.local_settings and vim.g.local_settings.suppress_link_warnings
  local list = type(all) == 'table' and all[group]
  if type(list) ~= 'table' then
    return false
  end
  return vim.tbl_contains(list, id) or vim.tbl_contains(list, '*')
end

local function read(path)
  local f = io.open(path, 'rb')
  if not f then
    return nil
  end
  local data = f:read '*a'
  f:close()
  return data
end

local function same_content(a, b)
  local data = read(a)
  return data ~= nil and data == read(b)
end

local function pretty(path)
  return vim.fn.fnamemodify(path, ':~')
end

-- a warning: shown in nvim on startup , printed to stderr from a script
local function warn(msg)
  if M.script then
    io.stderr:write('[warn] ' .. msg:gsub('\n', ' ') .. '\n')
  else
    vim.schedule(function()
      vim.notify(msg, vim.log.levels.WARN)
    end)
  end
end

-- what got linked , printed only from a script (startup stays quiet)
local function report(msg)
  if M.script then
    io.stdout:write(msg .. '\n')
  end
end

-- a warning for this link that :SuppressLinkWarning can hide
local function skip_warning(opts, why)
  if suppressed(opts.group, opts.id) then
    return
  end
  local key = opts.group .. '/' .. opts.id
  warned[key] = true
  warn(
    string.format(
      'Not linking %s , %s.\nTo hide this warning: :SuppressLinkWarning %s',
      pretty(opts.dest),
      why,
      key
    )
  )
end

-- link opts.dest to opts.src (a file or folder in this repo). opts.group and
-- opts.id name the link for suppressing its warning (ex. 'claude' , 'skills/nvim').
-- opts.needs: a folder that has to exist first (where the program keeps its
-- config , ex. ~/.config/fish). without it the link is skipped with a warning
function M.link(opts)
  local src, dest = opts.src, opts.dest
  if not vim.uv.fs_stat(src) then
    return
  end
  if opts.needs and not vim.uv.fs_stat(opts.needs) then
    skip_warning(opts, pretty(opts.needs) .. " doesn't exist")
    return
  end
  local here = vim.uv.fs_lstat(dest)
  if here then
    local real = vim.uv.fs_realpath(dest)
    if real and real == vim.uv.fs_realpath(src) then
      report('ok      ' .. pretty(dest))
      return -- already linked to us
    end
    if here.type == 'file' and same_content(src, dest) then
      report('ok      ' .. pretty(dest) .. ' (a copy)')
      return -- our copy (see below)
    end
    local what = here.type == 'link' and ('a link to ' .. (vim.uv.fs_readlink(dest) or '?'))
      or ('a ' .. here.type)
    skip_warning(opts, what .. ' is already there (it would link to ' .. pretty(src) .. ')')
    return
  end
  vim.fn.mkdir(vim.fs.dirname(dest), 'p')
  -- a junction on windows: a folder link that doesn't need admin rights
  local is_dir = vim.fn.isdirectory(src) == 1
  local ok, err = vim.uv.fs_symlink(src, dest, { dir = is_dir, junction = is_dir })
  -- a file link can need admin rights on windows , copy it there instead. a copy
  -- that still matches counts as ours , one that's out of date gets the warning
  local how = 'linked  '
  if not ok and not is_dir then
    ok, err = vim.uv.fs_copyfile(src, dest)
    how = 'copied  '
  end
  if not ok then
    warn('Could not link ' .. dest .. ': ' .. tostring(err))
  else
    report(how .. pretty(dest) .. ' -> ' .. pretty(src))
  end
end

-- a json string , without escaping / (vim.json.encode writes it as \/)
local function json_str(s)
  return '"' .. s:gsub('[\\"]', '\\%0') .. '"'
end

-- add group/id to suppress_link_warnings in .localsettings.json. only that
-- field's text is rewritten , the rest of the file stays as it is
function M.suppress(key)
  local group, id = key:match '^([^/]+)/(.+)$'
  if not group then
    vim.notify('Expected <group>/<id> , ex. claude/skills/nvim', vim.log.levels.ERROR)
    return
  end
  local ok_read, lines = pcall(vim.fn.readfile, settings_path, 'b')
  local text = ok_read and table.concat(lines, '\n') or ''
  local ok, data = pcall(vim.json.decode, text)
  if not ok or type(data) ~= 'table' then
    vim.notify('Could not read ' .. settings_path, vim.log.levels.ERROR)
    return
  end
  local all = type(data.suppress_link_warnings) == 'table' and data.suppress_link_warnings or {}
  local list = type(all[group]) == 'table' and all[group] or {}
  if not vim.tbl_contains(list, id) then
    table.insert(list, id)
  end
  all[group] = list

  local indent = text:match '\n([ \t]+)"' or '    '
  local groups = vim.tbl_keys(all)
  table.sort(groups)
  local rows = {}
  for i, g in ipairs(groups) do
    local items = vim.tbl_map(json_str, all[g])
    table.insert(
      rows,
      indent
        .. indent
        .. json_str(g)
        .. ': ['
        .. table.concat(items, ', ')
        .. ']'
        .. (i < #groups and ',' or '')
    )
  end
  local field = '"suppress_link_warnings": {\n' .. table.concat(rows, '\n') .. '\n' .. indent .. '}'

  local s, e = text:find '"suppress_link_warnings"%s*:%s*{[^}]*}'
  if s then
    text = text:sub(1, s - 1) .. field .. text:sub(e + 1)
  else
    -- add it as the last field , before the closing }
    local close = text:match '^.*()}'
    if not close then
      vim.notify('Could not find the end of ' .. settings_path, vim.log.levels.ERROR)
      return
    end
    local before = text:sub(1, close - 1):gsub('%s*$', '')
    local comma = before:sub(-1) == '{' and '' or ','
    text = before .. comma .. '\n' .. indent .. field .. '\n' .. text:sub(close)
  end
  vim.fn.writefile(vim.split(text, '\n'), settings_path, 'b')

  local settings = vim.g.local_settings or {}
  settings.suppress_link_warnings = all
  vim.g.local_settings = settings
  vim.notify('Link warning hidden: ' .. key)
end

-- the paths a <folder>/link.lua builds its links from. `root` is this repo
function M.env(root)
  local home = vim.fn.expand '~'
  local xdg = vim.env.XDG_CONFIG_HOME
  if xdg == nil or xdg == '' then
    xdg = vim.fs.joinpath(home, '.config')
  end
  return {
    home = home,
    xdg = xdg,
    repo = function(...)
      return vim.fs.joinpath(root, ...)
    end,
  }
end

-- make every link `list(env)` returns (a <folder>/link.lua's function)
function M.link_all(root, list)
  for _, opts in ipairs(list(M.env(root))) do
    M.link(opts)
  end
end

-- a <folder>/link.lua run as a script (nvim -l). nvim -l doesn't load the config ,
-- so the suppressions are read from .localsettings.json here
function M.run(root, list)
  M.script = true
  local ok, data = pcall(vim.json.decode, read(vim.fs.joinpath(root, '.localsettings.json')) or '')
  if ok and type(data) == 'table' then
    vim.g.local_settings = data
  end
  M.link_all(root, list)
end

-- everything this repo links somewhere else , from each folder's link.lua.
-- called once on startup
function M.setup()
  local root = vim.fn.stdpath 'config'
  for _, folder in ipairs(folders) do
    local file = vim.fs.joinpath(root, folder, 'link.lua')
    local chunk = loadfile(file)
    if chunk then
      -- 'as_module' tells the file it's loaded from here , not run as a script
      M.link_all(root, chunk 'as_module')
    end
  end
end

vim.api.nvim_create_user_command('SuppressLinkWarning', function(o)
  M.suppress(o.args)
end, {
  nargs = 1,
  desc = 'Hide a link warning for good (saved in .localsettings.json)',
  complete = function()
    return vim.tbl_keys(warned)
  end,
})

return M
