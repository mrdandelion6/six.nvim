-- shell/link.lua: links the shell hooks in this folder to where the shells read them.
-- nvim does this on startup (lua/core/links.lua) , install/bootstrap runs it after
-- installing nvim , and it runs by hand too:
--
--   nvim -l ~/.config/nvim/shell/link.lua
--
-- without fish installed the fish hook is left out , no warning. a link whose shell
-- isn't set up (no ~/.config/fish , no ~/.config/shell) is skipped with a warning.
-- :SuppressLinkWarning shell/<id> in nvim hides one for good

-- fish on PATH , or msys2's on windows (core/platform.lua adds it to nvim's PATH , a
-- shell running this script by hand may not have it)
local function has_fish()
  if vim.fn.executable 'fish' == 1 then
    return true
  end
  return vim.fn.has 'win32' == 1 and vim.uv.fs_stat 'C:/msys64/usr/bin/fish.exe' ~= nil
end

local function links(env)
  local list = {
    -- tells nvim a terminal's directory , run by the hooks below
    {
      group = 'shell',
      id = 'bin/notify_nvim',
      src = env.repo('shell', 'bin', 'notify_nvim'),
      dest = vim.fs.joinpath(env.home, '.local', 'bin', 'notify_nvim'),
    },
    -- sourced from ~/.config/shell by my bashrc
    {
      group = 'shell',
      id = 'nvim.bash',
      src = env.repo('shell', 'nvim.bash'),
      dest = vim.fs.joinpath(env.xdg, 'shell', 'nvim.bash'),
      needs = vim.fs.joinpath(env.xdg, 'shell'),
    },
  }
  -- fish sources everything in conf.d by itself
  if has_fish() then
    table.insert(list, {
      group = 'shell',
      id = 'nvim.fish',
      src = env.repo('shell', 'nvim.fish'),
      dest = vim.fs.joinpath(env.xdg, 'fish', 'conf.d', 'nvim.fish'),
      needs = vim.fs.joinpath(env.xdg, 'fish'),
    })
  end
  return list
end

-- run as a script (nvim -l): link from the repo this file is in
if (...) ~= 'as_module' then
  local me = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p')
  local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(me)))
  dofile(vim.fs.joinpath(root, 'lua', 'core', 'links.lua')).run(root, links)
  return
end

return links
