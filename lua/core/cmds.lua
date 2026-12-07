-- NOTE: this file contains both autocommands and commands for core/ features.
-- for autocommands that interact with plugins , see the lua files for those
-- specific plugins.
local utils = require 'core.utils'

-- VIMENTER (runs once on startup)
vim.api.nvim_create_autocmd('VimEnter', {
  once = true,
  callback = function()
    -- the folder of the file nvim opened , or the folder itself. a buffer
    -- that isn't a file (a terminal , term://… , from a restored session)
    -- gives the cwd instead
    local name = vim.api.nvim_buf_get_name(0):gsub('^oil://', '')
    if name == '' or name:match '^%a[%w+.-]*://' or vim.bo.buftype ~= '' and vim.fn.isdirectory(name) == 0 then
      vim.g.start_dir = vim.fn.getcwd()
    else
      vim.g.start_dir = vim.fn.fnamemodify(name, ':p:h')
    end
  end,
})

-- PANE
vim.cmd 'command! -nargs=1 Vr vertical resize <args>'
vim.cmd 'command! -nargs=1 Hr horizontal resize <args>'

local function open_term_in_split()
  local platform = require 'core.platform'
  local args = vim.fn.argv()

  vim.cmd 'vsplit | wincmd l'
  local ratio = 0.45
  if platform.is_windows() then
    -- terminals spawned inside windows for nvim cant shrink fastfetch
    -- output for some reason , so need more space.
    ratio = 0.52
  end
  local width = math.floor(vim.o.columns * ratio)
  vim.cmd('vertical resize ' .. width .. ' | terminal')
  vim.cmd 'startinsert'
end

vim.api.nvim_create_user_command('Vst', open_term_in_split, {})

-- TEXT
-- yank path of current buffer
vim.api.nvim_create_user_command('Yp', function()
  local path = vim.fn.expand '%:p:h'
  vim.fn.setreg('+', path)
  print('Yanked path: ' .. path)
end, { desc = 'Yank path the buffer lives in' })

-- yank full path of current file
vim.api.nvim_create_user_command('Yf', function()
  local path = vim.fn.expand '%:p'
  vim.fn.setreg('+', path)
  print('Yanked file path: ' .. path)
end, { desc = 'Yank full path of the current file' })

-- highlight when yanking (copying) text
vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Highlight when yanking (copying) text',
  group = vim.api.nvim_create_augroup('kickstart-highlight-yank', { clear = true }),
  callback = function()
    vim.highlight.on_yank()
  end,
})

-- GIT
-- DirChanged: buffers without a file (empty, help, ...) use the cwd's repo
vim.api.nvim_create_autocmd({ 'BufEnter', 'DirChanged' }, {
  callback = function()
    vim.g.git_root = utils.get_git_root()
  end,
})

-- open the real file when editing a symlink (so fugitive/gitsigns see the repo)
vim.api.nvim_create_autocmd('BufReadPost', {
  desc = 'Resolve symlinks to their real path',
  group = vim.api.nvim_create_augroup('resolve_symlinks', { clear = true }),
  callback = function(ev)
    local path = vim.api.nvim_buf_get_name(ev.buf)
    local real = vim.uv.fs_realpath(path)
    -- normalize both: on windows buffer names use / but fs_realpath returns \ ,
    -- so without this every file looked like a symlink and got reopened
    if real and vim.fs.normalize(real) ~= vim.fs.normalize(path) then
      vim.schedule(function()
        vim.cmd('keepalt edit ' .. vim.fn.fnameescape(real))
        pcall(vim.cmd, 'bwipeout ' .. ev.buf)
      end)
    end
  end,
})

-- reload files changed outside nvim (ex. by claude code running in a :terminal
-- here). autoread alone only checks on FocusGained , which never fires when
-- switching between nvim windows. :e would also reload , but it unloads the
-- buffer , which drops molten's kernel
vim.api.nvim_create_autocmd({ 'FocusGained', 'WinEnter', 'BufEnter', 'CursorHold', 'CursorHoldI' }, {
  desc = 'Reload files changed on disk',
  group = vim.api.nvim_create_augroup('auto_checktime', { clear = true }),
  callback = function()
    if vim.fn.mode() ~= 'c' and vim.fn.getcmdwintype() == '' then
      vim.cmd 'checktime'
    end
  end,
})

-- line numbers in :terminal windows. nvim's default TermOpen autocmd turns them
-- off in terminals , so turn them back on. always on , since toggling them by
-- mode changed the terminal's width on every switch and the program in it
-- (ex. claude code) redrew and jumped around. relative numbers only , since
-- with number on the column fits the largest absolute line , and terminals keep
-- up to 10000 lines of scrollback (6 columns). relative numbers only go up to
-- the window height , so the column stays at numberwidth (4).
-- floating windows are skipped: fzf-lua's pickers are terminals in a float too ,
-- and with no normal mode in them the numbers are of no use
vim.api.nvim_create_autocmd('TermOpen', {
  desc = 'Show relative line numbers in terminals',
  group = vim.api.nvim_create_augroup('term_numbers', { clear = true }),
  callback = function()
    if vim.api.nvim_win_get_config(0).relative ~= '' then
      return
    end
    -- opt_local (:setlocal) , not vim.wo (:set) , since :set also changes the
    -- window's global value , which every buffer later opened in that window
    -- (or a window split from it) inherits. with `nvim -c terminal` the
    -- terminal takes the first window , so files opened after had no number
    vim.opt_local.number = false
    vim.opt_local.relativenumber = true
  end,
})

-- QUIT
-- only :qa / :wqa / :qa! quit nvim. :q , :q! , :wq , :x (and ZZ , ZQ , <C-w>q)
-- in the last window hide its buffer instead , the way <C-d> in <leader>ft
-- does (core/terminals.lua: alternate buffer , another one , or oil). nothing
-- is deleted , so a terminal keeps running. with more than one window (or tab)
-- they close the window as usual. :quit spelled out is left alone

-- the current window is the only one that isn't floating , in the only tab
local function last_window()
  if #vim.api.nvim_list_tabpages() > 1 or vim.api.nvim_win_get_config(0).relative ~= '' then
    return false
  end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if win ~= vim.api.nvim_get_current_win() and vim.api.nvim_win_get_config(win).relative == '' then
      return false
    end
  end
  return true
end

-- `cmd` is 'q' , 'wq' or 'x'
local function quit(cmd, bang)
  local ok, err = pcall(function()
    local b = bang and '!' or ''
    if not last_window() then
      vim.cmd(cmd .. b)
      return
    end
    if cmd == 'wq' then
      vim.cmd('write' .. b)
    elseif cmd == 'x' then
      vim.cmd('update' .. b)
    end
    local buf = vim.api.nvim_get_current_buf()
    require('core.terminals').leave(0, buf)
    if vim.api.nvim_get_current_buf() == buf then
      vim.notify('Last window , nothing else to show. :qa quits nvim', vim.log.levels.INFO)
    end
  end)
  if not ok then
    -- just "E37: No write since last change" , not the lua traceback
    vim.api.nvim_echo({ { tostring(err):match 'E%d+:.*' or tostring(err), 'ErrorMsg' } }, true, {})
  end
end

for name, cmd in pairs { Quit = 'q', WQuit = 'wq', XQuit = 'x' } do
  vim.api.nvim_create_user_command(name, function(opts)
    quit(cmd, opts.bang)
  end, { bang = true, desc = ':' .. cmd .. ' that hides the buffer in the last window instead of quitting' })
  -- typed :q / :q! / :wq / :x become :Quit / :Quit! ... only when that's the
  -- whole command line , so :q in the middle of something else stays
  vim.keymap.set('ca', cmd, function()
    if vim.fn.getcmdtype() == ':' and vim.fn.getcmdline() == cmd then
      return name
    end
    return cmd
  end, { expr = true, desc = ':' .. name })
end

vim.keymap.set('n', 'ZZ', '<cmd>XQuit<cr>', { desc = ':x , hides the buffer in the last window' })
vim.keymap.set('n', 'ZQ', '<cmd>Quit!<cr>', { desc = ':q! , hides the buffer in the last window' })
vim.keymap.set('n', '<C-w>q', '<cmd>Quit<cr>', { desc = ':q , hides the buffer in the last window' })
vim.keymap.set('n', '<C-w><C-q>', '<cmd>Quit<cr>', { desc = ':q , hides the buffer in the last window' })

-- BUFFER DELETE
-- :bd on a terminal (claude or any other) ends its job and deletes it with no
-- E89 "will be killed" , the way <C-d> in <leader>ft / <leader>fc does
-- (core/terminals.lua: each window showing it switches away , none close).
-- other buffers go through the usual :bd. takes buffer numbers / names too
vim.api.nvim_create_user_command('BDelete', function(opts)
  local bufs = {}
  for _, arg in ipairs(opts.fargs) do
    table.insert(bufs, tonumber(arg) or vim.fn.bufnr(arg))
  end
  if #bufs == 0 then
    bufs = { vim.api.nvim_get_current_buf() }
  end
  for _, buf in ipairs(bufs) do
    local ok, err = pcall(function()
      if buf > 0 and vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == 'terminal' then
        require('core.terminals').delete(buf)
      else
        vim.cmd('bdelete' .. (opts.bang and '!' or '') .. ' ' .. buf)
      end
    end)
    if not ok then
      vim.api.nvim_echo({ { tostring(err):match 'E%d+:.*' or tostring(err), 'ErrorMsg' } }, true, {})
    end
  end
end, { bang = true, nargs = '*', complete = 'buffer', desc = ':bd that deletes a running terminal without E89' })

-- typed :bd becomes :BDelete when it starts the command line , so :bd 5 too
vim.keymap.set('ca', 'bd', function()
  if vim.fn.getcmdtype() == ':' and vim.fn.getcmdline() == 'bd' then
    return 'BDelete'
  end
  return 'bd'
end, { expr = true, desc = ':BDelete' })

-- TODO: add commands and keymaps for C++ compilation
