-- apply.lua: apply a config change to the nvim this shell runs in ($NVIM) , live , and
-- press <CR> on the "Press ENTER" prompts it leaves behind. runs as its own headless nvim
-- that talks to $NVIM over rpc:
--
--   nvim --headless -l apply.lua core <module>   reload a lua/core module (core.git_checks)
--   nvim --headless -l apply.lua plugin <name>   re-run a plugin's spec and config (fzf-lua)
--   nvim --headless -l apply.lua unstick         only press <CR> on a waiting prompt
--
-- nvim_get_mode answers even while nvim waits on a prompt , so this only presses <CR> when
-- the mode says it's a hit-enter prompt (r) , never blind. a --more-- prompt (rm) gets q ,
-- a confirm (r?) is left for the user. prints what the reload printed and how many
-- prompts it pressed. exit codes: 0 ok , 1 the reload raised an error , 2 usage / no nvim
local addr = os.getenv 'NVIM'
local cmd, name = _G.arg[1], _G.arg[2]

local function die(msg, code)
  io.stderr:write('apply: ' .. msg .. '\n')
  os.exit(code or 2)
end

-- print() under nvim -l doesn't end the line
local function out(msg)
  io.stdout:write(msg .. '\n')
end

if not addr or addr == '' then
  die '$NVIM is not set , this shell is not inside a nvim :terminal'
end
if cmd ~= 'unstick' and (cmd ~= 'core' and cmd ~= 'plugin' or not name) then
  die 'usage: apply.lua core <module> | plugin <name> | unstick'
end

local ok_conn, ch = pcall(vim.fn.sockconnect, 'pipe', addr, { rpc = true })
if not ok_conn or ch == 0 then
  die('cant connect to ' .. addr)
end

local pressed = 0

-- one look at the mode , pressing a key if it's a prompt. returns true when nvim is free
local function settle()
  local mode = vim.rpcrequest(ch, 'nvim_get_mode')
  if mode.mode == 'r' then
    vim.rpcrequest(ch, 'nvim_input', '<CR>')
    pressed = pressed + 1
    return false
  elseif mode.mode == 'rm' then
    vim.rpcrequest(ch, 'nvim_input', 'q')
    pressed = pressed + 1
    return false
  elseif mode.mode == 'r?' then
    die 'nvim waits on a confirm prompt , left it for the user'
  end
  return not mode.blocking
end

-- wait until nvim is free and stays free for a moment (a prompt can come right after)
local function wait_free(ms)
  local free_for, waited = 0, 0
  while waited < ms do
    if settle() then
      free_for = free_for + 50
      if free_for >= 300 then
        return true
      end
    else
      free_for = 0
    end
    vim.uv.sleep(50)
    waited = waited + 50
  end
  return false
end

if not wait_free(3000) then
  die 'nvim is busy (waiting on a key in the middle of a mapping?) , try again'
end

if cmd == 'unstick' then
  out(('pressed %d prompt(s)'):format(pressed))
  os.exit(0)
end

-- the reload runs in nvim , scheduled so this rpc call returns before any prompt shows.
-- it saves its result and the new :messages in g:nvim_apply
local code = [[
local cmd, name = ...
vim.g.nvim_apply = nil
vim.schedule(function()
  local function messages()
    return vim.api.nvim_exec2('messages', { output = true }).output
  end
  local before = messages()
  local ok, err = pcall(function()
    if cmd == 'plugin' then
      -- lualine creates libuv refresh timers at module load time and never
      -- stops them on unload , so reloading it leaves the old instance fighting
      -- the new one (ex. flashing winbar labels). stop its timers first.
      if name == 'lualine.nvim' and type(package.loaded.lualine) == 'table' then
        local ll = package.loaded.lualine
        pcall(ll.hide)
        if type(ll.refresh) == 'function' then
          local i = 1
          while true do
            local k, v = debug.getupvalue(ll.refresh, i)
            if not k then
              break
            end
            if k == 'timers' and type(v) == 'table' then
              for _, t in pairs(v) do
                if type(t) == 'userdata' then
                  pcall(vim.uv.timer_stop, t)
                  pcall(vim.uv.close, t)
                end
              end
              break
            end
            i = i + 1
          end
        end
      end
      require('lazy.core.loader').reload(name)
      return
    end
    local mod = name:gsub('%.lua$', ''):gsub('^lua[/.]', ''):gsub('/', '.')
    if not mod:match '^core%.' then
      mod = 'core.' .. mod
    end
    package.loaded[mod] = nil
    local m = require(mod)
    -- init.lua runs require('core.x').setup() for some modules , run it again for those
    local init = table.concat(vim.fn.readfile(vim.fn.stdpath 'config' .. '/init.lua'), '\n')
    local called = init:find("require('" .. mod .. "').setup()", 1, true)
    if called and type(m) == 'table' and type(m.setup) == 'function' then
      m.setup()
    end
  end)
  local after = messages()
  local new = after:sub(1, #before) == before and after:sub(#before + 1) or after
  vim.g.nvim_apply = { ok = ok, err = ok and '' or tostring(err), messages = vim.trim(new) }
end)
]]
vim.rpcrequest(ch, 'nvim_exec_lua', code, { cmd, name })

-- wait for it , pressing <CR> on its prompts
local result
for _ = 1, 200 do
  if settle() then
    result = vim.rpcrequest(ch, 'nvim_exec_lua', 'return vim.g.nvim_apply', {})
    if result and result ~= vim.NIL then
      break
    end
  end
  vim.uv.sleep(50)
end
wait_free(1500)

if not result or result == vim.NIL then
  die 'no result from nvim after 10s'
end
vim.rpcrequest(ch, 'nvim_exec_lua', 'vim.g.nvim_apply = nil', {})
if result.messages ~= '' then
  out(result.messages)
end
out(
  ('%s %s %s , pressed %d prompt(s)'):format(
    cmd,
    name,
    result.ok and 'reloaded' or 'FAILED',
    pressed
  )
)
if not result.ok then
  io.stderr:write(result.err .. '\n')
  os.exit(1)
end
os.exit(0)
