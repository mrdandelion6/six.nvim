-- LINKS:
-- files and folders from this repo that other programs read from their own
-- folders (ex. the nvim skill in ~/.claude/skills). they're linked there on
-- startup , so they're tracked in this repo only (the other repos gitignore
-- them). something already in a link's place is never replaced: you get a
-- warning instead , and :SuppressLinkWarning <group>/<id> hides it for good.
-- suppressions are saved in .localsettings.json:
--   "suppress_link_warnings": { "claude": ["skills/nvim"] }
-- a group's list can hold "*" to hide all of that group's warnings
local M = {}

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

-- link opts.dest to opts.src (a file or folder in this repo). opts.group and
-- opts.id name the link for suppressing its warning (ex. 'claude' , 'skills/nvim')
function M.link(opts)
  local src, dest = opts.src, opts.dest
  if not vim.uv.fs_stat(src) then
    return
  end
  local here = vim.uv.fs_lstat(dest)
  if here then
    local real = vim.uv.fs_realpath(dest)
    if real and real == vim.uv.fs_realpath(src) then
      return -- already linked to us
    end
    if here.type == 'file' and same_content(src, dest) then
      return -- our copy (see below)
    end
    if suppressed(opts.group, opts.id) then
      return
    end
    local key = opts.group .. '/' .. opts.id
    warned[key] = true
    local what = here.type == 'link' and ('a link to ' .. (vim.uv.fs_readlink(dest) or '?'))
      or ('a ' .. here.type)
    vim.schedule(function()
      vim.notify(
        string.format(
          'Not linking %s , %s is already there (it would link to %s).\nTo hide this warning: :SuppressLinkWarning %s',
          vim.fn.fnamemodify(dest, ':~'),
          what,
          vim.fn.fnamemodify(src, ':~'),
          key
        ),
        vim.log.levels.WARN
      )
    end)
    return
  end
  vim.fn.mkdir(vim.fs.dirname(dest), 'p')
  -- a junction on windows: a folder link that doesn't need admin rights
  local is_dir = vim.fn.isdirectory(src) == 1
  local ok, err = vim.uv.fs_symlink(src, dest, { dir = is_dir, junction = is_dir })
  -- a file link can need admin rights on windows , copy it there instead. a copy
  -- that still matches counts as ours , one that's out of date gets the warning
  if not ok and not is_dir then
    ok, err = vim.uv.fs_copyfile(src, dest)
  end
  if not ok then
    vim.schedule(function()
      vim.notify('Could not link ' .. dest .. ': ' .. tostring(err), vim.log.levels.WARN)
    end)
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

-- everything this repo links somewhere else. called once on startup
function M.setup()
  local config = vim.fn.stdpath 'config'
  local home = vim.fn.expand '~'
  local xdg = vim.env.XDG_CONFIG_HOME
  if xdg == nil or xdg == '' then
    xdg = vim.fs.joinpath(home, '.config')
  end
  local function repo(...)
    return vim.fs.joinpath(config, ...)
  end

  -- SHELL: the hooks that tell nvim a terminal's directory (see shell/)
  M.link {
    group = 'shell',
    id = 'bin/notify_nvim',
    src = repo('shell', 'bin', 'notify_nvim'),
    dest = vim.fs.joinpath(home, '.local', 'bin', 'notify_nvim'),
  }
  M.link {
    group = 'shell',
    id = 'nvim.bash',
    src = repo('shell', 'nvim.bash'),
    dest = vim.fs.joinpath(xdg, 'shell', 'nvim.bash'),
  }
  M.link {
    group = 'shell',
    id = 'nvim.fish',
    src = repo('shell', 'nvim.fish'),
    dest = vim.fs.joinpath(xdg, 'fish', 'conf.d', 'nvim.fish'),
  }

  -- CLAUDE: only with claude code installed (core/claude.lua)
  local claude = require 'core.claude'
  if claude.available() then
    M.link {
      group = 'claude',
      id = 'skills/nvim',
      src = repo('claude', 'skills', 'nvim'),
      dest = vim.fs.joinpath(claude.dir(), 'skills', 'nvim'),
    }
    M.link {
      group = 'claude',
      id = 'bin/nvim_claude',
      src = repo('shell', 'bin', 'nvim_claude'),
      dest = vim.fs.joinpath(home, '.local', 'bin', 'nvim_claude'),
    }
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
