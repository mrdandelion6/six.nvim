return { -- for persisting neovim sessions.
  'rmagatti/auto-session',
  priority = 999, -- this is needed.
  -- without the above , if statusline.lua loads first , terminal title won't
  -- update.
  config = function()
    local auto_session = require 'auto-session'

    auto_session.setup {
      log_level = 'error',
      auto_session_enable_last_session = false,
      auto_session_root_dir = vim.fn.stdpath 'data' .. '/sessions/',
      auto_session_enabled = true,
      auto_save_enabled = false,
      auto_restore_enabled = true,
      auto_session_suppress_dirs = nil,
      auto_session_use_git_branch = nil,
      session_lens = {
        picker = 'fzf', -- <C-d> in the picker deletes a session
      },
    }

    -- automatically save the session when exiting nvim if session exists.
    vim.api.nvim_create_autocmd('VimLeavePre', {
      callback = function()
        if auto_session.session_exists_for_cwd() then
          auto_session.save_session()
        end
      end,
    })

    -- if opened path is a directory and new session , start in oil
    vim.api.nvim_create_autocmd('VimEnter', {
      callback = function()
        local args = vim.fn.argv()
        local started_with_directory = #args == 1 and vim.fn.isdirectory(args[1]) == 1

        if started_with_directory and not auto_session.session_exists_for_cwd() then
          require('oil').open(args[1])
        end
      end,
    })

    -- added this because no message was displaying automatically.
    local function delete_session_with_notification()
      if auto_session.session_exists_for_cwd() then
        auto_session.delete_session()
        vim.notify('Deleted session: ' .. vim.fn.getcwd(), vim.log.levels.INFO)
      else
        vim.notify('Session does not exist: ' .. vim.fn.getcwd(), vim.log.levels.WARN)
      end
    end

    vim.keymap.set('n', '<leader>sq', function()
      auto_session.save_session()
    end, { desc = '[S]ession [Q]uicksave(CWD)' })

    vim.keymap.set('n', '<leader>ss', auto_session.search, { desc = '[S]earch [S]essions' })

    vim.keymap.set(
      'n',
      '<leader>sd',
      delete_session_with_notification,
      { desc = '[S]ession [D]elete (CWD)' }
    )
  end,
}
