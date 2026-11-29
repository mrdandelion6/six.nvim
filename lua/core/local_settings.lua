local platform = require 'core.platform'

-- fill in $VAR / ${VAR} and a leading ~ in a venv_path setting. unset variables become
-- empty. returns '' when nothing is left , so callers can tell the setting is invalid.
-- same rules as resolve_venv_path in install/common.sh
local function resolve_venv_path(raw)
  local function env(name)
    return os.getenv(name) or ''
  end
  local path = raw:gsub('%${([%a_][%w_]*)}', env):gsub('%$([%a_][%w_]*)', env)
  path = vim.trim(path)
  if path:sub(1, 1) == '~' then
    path = vim.env.HOME .. path:sub(2)
  end
  return (path:gsub('/+$', '')) -- may or may not end in a slash
end

local function verify_settings_format(settings)
  if not settings then
    print 'ERROR (core/local_settings.lua): settings is nil. TIP: run cp .localsettings_template.json .localsettings.json.'
    return 1
  elseif not settings.venv_path and not platform.is_windows() then
    print 'ERROR (core/local_settings.lua): settings.env_path is nil. TIP: see .localsettings_template.json for example.'
    return 1
  end
  return 0
end

-- read .localsettings.json
local settings_path = vim.fn.stdpath 'config' .. '/.localsettings.json'
local exists = vim.fn.filereadable(settings_path)
if exists == 0 then
  print(
    'WARNING (local_settings.lua): .localsettings.json not found at: '
      .. settings_path
      .. '. generating file from .localsettings_template.json'
  )
  local template_path = vim.fn.stdpath 'config' .. '/.localsettings_template.json'
  platform.cp(template_path, settings_path)
  local copy_success = vim.v.shell_error == 0
  if not copy_success then
    print 'ERROR (local_settings.lua): failed to copy template file'
  end
end

-- load local settings globally
local success, settings = pcall(function()
  return vim.fn.json_decode(vim.fn.readfile(settings_path, 'b'))
end)

if not success then
  print('ERROR (local_settings.lua): issue parsing json file: ' .. settings)
elseif verify_settings_format(settings) == 0 then
  -- the shared layout file vim , bash and fish also read. the setting only overrides it
  if type(settings.keyboard_layout_path) ~= 'string' or settings.keyboard_layout_path == '' then
    settings.keyboard_layout_path = '~/.config/editor/layout'
  end
  settings.keyboard_layout_path = vim.fn.expand(settings.keyboard_layout_path)
  settings.keyboard_layout = 'qwerty'
  vim.g.local_settings = settings
end

-- apply local settings
if vim.g.local_settings then
  -- read keyboard layout from separate file. if it doesn't exist yet , create it with the
  -- current layout (qwerty by default) instead of erroring
  local layout_path = vim.g.local_settings.keyboard_layout_path
  if vim.fn.filereadable(layout_path) == 0 then
    vim.fn.mkdir(vim.fn.fnamemodify(layout_path, ':h'), 'p')
    vim.fn.writefile({ vim.g.local_settings.keyboard_layout }, layout_path)
    print(
      'NOTE (local_settings.lua): no layout file at '
        .. layout_path
        .. ' , created it with '
        .. vim.g.local_settings.keyboard_layout
    )
  end
  local success, layout = pcall(function()
    return vim.trim(vim.fn.readfile(layout_path)[1])
  end)
  if not success then
    print('ERROR (local_settings.lua): issue parsing layout file: ' .. layout)
  else
    local settings = vim.g.local_settings
    settings.keyboard_layout = layout
    vim.g.local_settings = settings
  end

  -- python virtual environment (<venv_path>/neovim). only molten uses it , and molten is
  -- linux only , so windows skips this. vim.g.venv_valid guards anything that needs it
  vim.g.venv_valid = false
  if not platform.is_windows() then
    local raw = vim.g.local_settings.venv_path or ''
    local venv_path = resolve_venv_path(raw)
    if venv_path == '' then
      vim.schedule(function()
        vim.notify(
          'venv_path in .localsettings.json is empty after filling in variables (it is "'
            .. raw
            .. '"). set it to a path , or set the variable it uses. python features (molten) are off',
          vim.log.levels.WARN
        )
      end)
    else
      vim.g.python3_host_prog = venv_path .. '/neovim/bin/python'
      vim.g.venv_valid = true
    end
  end

  -- custom shell
  if vim.g.local_settings.shell then
    vim.o.shell = vim.g.local_settings.shell
  end
end
