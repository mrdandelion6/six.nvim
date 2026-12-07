-- claude/link.lua: links the claude code skills in this folder into claude's config
-- folder , and the nvim_claude wrapper into ~/.local/bin. nothing without claude code
-- installed. nvim does this on startup (lua/core/links.lua) , install/bootstrap runs it
-- after installing nvim , and it runs by hand too:
--
--   nvim -l ~/.config/nvim/claude/link.lua
--
-- with claude installed but no ~/.claude (or $CLAUDE_CONFIG_DIR) yet , the skills are
-- skipped with a warning. :SuppressLinkWarning claude/<id> in nvim hides one for good
local function links(env)
  if vim.fn.executable 'claude' == 0 then
    return {}
  end
  local dir = vim.env.CLAUDE_CONFIG_DIR
  if dir == nil or dir == '' then
    dir = vim.fs.joinpath(env.home, '.claude')
  end
  local list = {}
  for _, skill in ipairs { 'nvim', 'nvim-config' } do
    table.insert(list, {
      group = 'claude',
      id = 'skills/' .. skill,
      src = env.repo('claude', 'skills', skill),
      dest = vim.fs.joinpath(dir, 'skills', skill),
      needs = dir,
    })
  end
  -- the claude wrapper , see doc/features/claude.md
  table.insert(list, {
    group = 'claude',
    id = 'bin/nvim_claude',
    src = env.repo('shell', 'bin', 'nvim_claude'),
    dest = vim.fs.joinpath(env.home, '.local', 'bin', 'nvim_claude'),
  })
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
