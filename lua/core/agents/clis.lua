-- AGENT CLIS:
-- the coding agent CLIs core/agents knows how to run in a terminal buffer. one
-- entry each , so adding another CLI is one more entry here. fields:
--   exe          the executable
--   desc_name    how keymap descriptions name it ([C]laude , [A]GY)
--   prompt_flag  flag that adds to the system prompt (the nvim skill's prompt) ,
--                nil if the CLI has none
--   continue     args for the cwd's last chat
--   resume       args for the CLI's own session picker , if it has some
--   resume_cmd   else: the command typed into a new chat to open the picker , once
--                the text `ready` is on screen
--   session_pat  finds the session id in what the CLI prints when it quits
--   session_flag the flag that resumes that id (for <leader>cs)
--   clear        keys that clear its input box (core/agents has its own for
--                claude in vim mode)
--   proc         true if a process name is this CLI (for terminals started by hand)
--   color        rgb for the picker's text and nerd font tags
--   nerd_icon    nerd font glyph , icon_font: glyph in SixNvimIcons.ttf ,
--   text_tag     tag without either font
--   key          the letter after <leader>c in its keymaps (<leader>ccc , <leader>cac)
local M = {}

M.list = {
  claude = {
    exe = 'claude',
    desc_name = '[C]laude',
    prompt_flag = '--append-system-prompt',
    continue = { '--continue' },
    resume = { '--resume' },
    session_pat = 'claude %-%-resume (%x+%-%x+%-%x+%-%x+%-%x+)',
    session_flag = '--resume',
    clear = '\21',
    proc = function(name)
      return name:match '^claude' ~= nil
    end,
    color = { 217, 119, 87 },
    nerd_icon = '\u{f0bc9}',
    icon_font = '\u{e0f0}',
    text_tag = '[Claude]',
    key = 'c',
  },
  agy = {
    exe = 'agy',
    desc_name = '[A]GY',
    prompt_flag = nil,
    continue = { '--continue' },
    -- its --resume needs an id , and -i '/resume' goes to a skill of that name
    resume_cmd = '/resume',
    ready = '? for shortcuts',
    session_pat = 'agy %-%-conversation=(%x+%-%x+%-%x+%-%x+%-%x+)',
    session_flag = '--conversation',
    -- one <C-u> only clears one line
    clear = ('\21'):rep(20),
    proc = function(name)
      return name == 'agy' or name:match '^agy%.' ~= nil
    end,
    color = { 66, 133, 244 },
    nerd_icon = '\u{f303}',
    icon_font = '\u{e0f1}',
    text_tag = '[AGY]',
    key = 'a',
  },
}

-- the order they're listed and checked in
M.order = { 'claude', 'agy' }

function M.get(name)
  return M.list[name]
end

-- true if the CLI `name` is installed
function M.installed(name)
  local cli = M.list[name]
  return cli ~= nil and vim.fn.executable(cli.exe) == 1
end

-- the installed CLIs' names , in M.order
function M.available()
  local out = {}
  for _, name in ipairs(M.order) do
    if M.installed(name) then
      table.insert(out, name)
    end
  end
  return out
end

-- the CLI a process name (or an executable's basename) belongs to , or nil
function M.from_proc(name)
  name = name or ''
  for _, cli_name in ipairs(M.order) do
    if M.list[cli_name].proc(name) then
      return cli_name
    end
  end
  return nil
end

return M
