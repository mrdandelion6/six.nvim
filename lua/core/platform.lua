local M = {}
M.platform = nil

if vim.fn.has 'win32' == 1 or vim.fn.has 'win64' == 1 then
  M.platform = 'windows'
elseif vim.fn.has 'mac' == 1 or vim.fn.has 'macunix' == 1 then
  M.platform = 'mac'
elseif vim.fn.has 'unix' == 1 then
  M.platform = 'linux'
else
  print 'ERROR (platform.lua): platform not recognized'
end

function M.is_linux()
  return M.platform == 'linux'
end

function M.is_wsl()
  return M.is_linux() and vim.fn.system('uname -r'):lower():match 'microsoft' ~= nil
end

function M.is_mac()
  return M.platform == 'mac'
end

function M.is_windows()
  return M.platform == 'windows'
end

-- helper function to handle errors and return results
local function execute_command(cmd)
  local result = vim.fn.system(cmd)
  local success = vim.v.shell_error == 0

  if not success then
    print('ERROR: ' .. result)
  end

  return success, result
end

-- helper function to escape paths for shell commands
local function escape_path(path)
  if M.platform == 'windows' then
    -- For PowerShell, escape single quotes and wrap in single quotes
    path = path:gsub("'", "''")
    return "'" .. path .. "'"
  else
    -- for unix shells , use vim's shellescape
    return vim.fn.shellescape(path)
  end
end

-- copy file(s) from src to dst
function M.cp(src, dst)
  -- Ensure paths are provided
  if not src or not dst then
    print 'ERROR: Source and destination paths are required'
    return false
  end

  local cmd = ''

  if M.platform == 'windows' then
    -- Check if PowerShell is available
    local has_powershell = vim.fn.executable 'powershell' == 1 or vim.fn.executable 'pwsh' == 1
    local powershell_cmd = vim.fn.executable 'pwsh' == 1 and 'pwsh' or 'powershell'

    if has_powershell then
      -- Use PowerShell's Copy-Item
      src = escape_path(src)
      dst = escape_path(dst)
      cmd = powershell_cmd
        .. ' -NoProfile -Command "Copy-Item -Path '
        .. src
        .. ' -Destination '
        .. dst
        .. ' -Force -Recurse"'
    else
      -- Fallback to cmd's copy
      cmd = 'copy /Y "' .. src:gsub('/', '\\') .. '" "' .. dst:gsub('/', '\\') .. '"'
    end
  else
    -- Unix (Linux/macOS) systems use cp
    src = escape_path(src)
    dst = escape_path(dst)
    cmd = 'cp -rf ' .. src .. ' ' .. dst
  end

  return execute_command(cmd)
end

-- move file(s) from src to dst
function M.mv(src, dst)
  -- Ensure paths are provided
  if not src or not dst then
    print 'ERROR: Source and destination paths are required'
    return false
  end

  local cmd = ''

  if M.platform == 'windows' then
    -- Check if PowerShell is available
    local has_powershell = vim.fn.executable 'powershell' == 1 or vim.fn.executable 'pwsh' == 1
    local powershell_cmd = vim.fn.executable 'pwsh' == 1 and 'pwsh' or 'powershell'

    if has_powershell then
      -- Use PowerShell's Move-Item
      src = escape_path(src)
      dst = escape_path(dst)
      cmd = powershell_cmd
        .. ' -NoProfile -Command "Move-Item -Path '
        .. src
        .. ' -Destination '
        .. dst
        .. ' -Force"'
    else
      -- Fallback to cmd's move
      cmd = 'move /Y "' .. src:gsub('/', '\\') .. '" "' .. dst:gsub('/', '\\') .. '"'
    end
  else
    -- Unix (Linux/macOS) systems use mv
    src = escape_path(src)
    dst = escape_path(dst)
    cmd = 'mv -f ' .. src .. ' ' .. dst
  end

  return execute_command(cmd)
end

function M.set_shell()
  if M.platform ~= 'windows' then
    return
  end

  local bash = 'C:/msys64/usr/bin/bash.exe'

  -- msys2
  if vim.fn.executable(bash) == 1 then
    vim.opt.shell = bash
    vim.opt.shellcmdflag = '-c'
    vim.opt.shellquote = ''
    vim.opt.shellxquote = ''
    vim.opt.shellredir = '>%s 2>&1'
    vim.opt.shellpipe = '2>&1 | tee'

    -- appended so windows and scoop tools still come first
    vim.env.PATH = vim.env.PATH .. ';C:\\msys64\\usr\\bin'

  -- poopyshell
  else
    vim.opt.shell = 'powershell'
    vim.opt.shellcmdflag = '-command'
    vim.opt.shellquote = '"'
    vim.opt.shellxquote = ''
  end

  -- for linux default is already /bin/bash
end

-- treesitter parsers are compiled by the tree-sitter cli. on windows it calls msvc's cl.exe
-- unless CC names another compiler , and cl.exe usually isn't on PATH outside the
-- developer prompt. so point CC at the first compiler we find (keeps a CC you set yourself)
function M.set_compiler()
  if M.platform ~= 'windows' or (vim.env.CC and vim.env.CC ~= '') then
    return
  end
  for _, cc in ipairs { 'gcc', 'clang', 'zig' } do
    if vim.fn.executable(cc) == 1 then
      vim.env.CC = cc == 'zig' and 'zig cc' or cc
      return
    end
  end
end

function M.startup()
  M.set_shell()
  M.set_compiler()
end

return M
