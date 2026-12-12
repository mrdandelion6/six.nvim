--[[

  NOTE: HELP:

    :help
      This will open up a help window with some basic information
      about reading, navigating and searching the builtin help documentation.

    "<space>sh"
      to [s]earch the [h]elp documentation,
      which is very useful when you're not exactly sure of what you're looking for.

    "<space>sk"
      to [s]earch for the set [k]eymaps easily.

    crash demo of lua
      https://learnxinyminutes.com/docs/lua/

    :help lua-guide
      reference for how neovim integrates lua after you understand some basic lua.

    learn lua in depth and how to use it in neovim
      https://github.com/mrdandelion6/learn-to-code/blob/main/languages/lua/notes.lua

    kickstart.nvim setup guide
      https://github.com/mrdandelion6/Learn-to-Code/blob/main/topics/using-vim/neovim.md

    intro to vim and vim motions guide
      https://github.com/mrdandelion6/Learn-to-Code/blob/main/topics/using-vim/vim.md

    :checkhealth
      if you experience any errors while trying to install kickstart, run `:checkhealth` for more info.

--]]

vim.g.mapleader = ' '
vim.g.maplocalleader = ' '
vim.g.have_nerd_font = true

-- tools install/bootstrap.sh installs only for nvim (tree-sitter , stylua). put first on nvim's
-- PATH so the versions pinned in install/versions.env win over any other copy on the system
local bootstrap_bin = vim.fn.stdpath 'data' .. '/bootstrap/bin'
if vim.fn.isdirectory(bootstrap_bin) == 1 then
  local sep = vim.fn.has 'win32' == 1 and ';' or ':' -- windows separates PATH entries with ;
  vim.env.PATH = bootstrap_bin .. sep .. vim.env.PATH
end

require('core.lazy').boostrap()

local platform = require 'core.platform'
require 'core.options'
require('core.theme.switch').setup()
require 'core.clipboard'
require 'core.local_settings'
require 'core.keymaps'
require 'core.cmds'
require 'core.cursor'
require 'core.format'
require 'core.filetype'
require('core.claude').setup()
require('core.terminals').setup()
require('core.links').setup()

local specs = {
  { import = 'plugins.editor' },
  { import = 'plugins.integrations' },
  { import = 'plugins.language_support' },
  { import = 'plugins.nav' },
  { import = 'plugins.ui' },
  { import = 'plugins.workflow' },
}

-- notebook plugins are unstable on windows
if platform.is_linux() then
  table.insert(specs, { import = 'plugins.notebooks' })
end

-- import any local plugins not in git if they exist
local local_path = vim.fn.stdpath 'config' .. '/lua/local'
if vim.fn.isdirectory(local_path) == 1 then
  table.insert(specs, { import = 'local' })
end

require('lazy').setup(specs, require('core.icons').lazy)
