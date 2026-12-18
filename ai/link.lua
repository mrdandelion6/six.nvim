-- ai/link.lua: links the agent skills in this folder into the shared ~/.ai/skills
-- (read by claude code and antigravity) , and the nvim_agent wrapper into ~/.local/bin.
-- nothing without claude or agy installed. nvim does this on startup
-- (lua/core/links.lua) , install/bootstrap runs it after installing nvim , and it runs
-- by hand too:
--
--   nvim -l ~/.config/nvim/ai/link.lua
--
-- without ~/.ai , the skills go in claude's own folder (~/.claude , or
-- $CLAUDE_CONFIG_DIR). with neither there yet they're skipped with a warning.
-- :SuppressLinkWarning ai/<id> in nvim hides one for good
local function links(env)
  local has_claude = vim.fn.executable 'claude' == 1
  local has_agy = vim.fn.executable 'agy' == 1
  if not has_claude and not has_agy then
    return {}
  end
  local skills_root = vim.fs.joinpath(env.home, '.ai')
  if vim.fn.isdirectory(skills_root) == 0 then
    local dir = vim.env.CLAUDE_CONFIG_DIR
    if dir == nil or dir == '' then
      dir = vim.fs.joinpath(env.home, '.claude')
    end
    skills_root = dir
  end
  local list = {}
  for _, skill in ipairs { 'nvim', 'nvim-config' } do
    table.insert(list, {
      group = 'ai',
      id = 'skills/' .. skill,
      src = env.repo('ai', 'skills', skill),
      dest = vim.fs.joinpath(skills_root, 'skills', skill),
      needs = skills_root,
    })
  end
  -- the agent wrapper , see doc/features/agents.md
  table.insert(list, {
    group = 'ai',
    id = 'bin/nvim_agent',
    src = env.repo('shell', 'bin', 'nvim_agent'),
    dest = vim.fs.joinpath(env.home, '.local', 'bin', 'nvim_agent'),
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
