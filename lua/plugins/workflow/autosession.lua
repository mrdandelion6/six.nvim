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
        picker = 'fzf',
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

    -- delete every saved session after asking. deletes the files directly ,
    -- since delete_session_file() would print a notification for each one.
    local function delete_all_sessions()
      local lib = require 'auto-session.lib'
      local sessions = lib.get_session_list(auto_session.get_root_dir())
      if #sessions == 0 then
        vim.notify('No sessions to delete', vim.log.levels.WARN)
        return
      end

      -- yes / no picker , same size as the vim.ui.select window (ex. molten's
      -- kernel prompt). no is first so enter alone doesn't delete anything.
      require('fzf-lua').fzf_exec({ 'No', 'Yes' }, {
        prompt = ' ',
        winopts = {
          height = 0.30,
          width = 0.50,
          title = ' Delete all ' .. #sessions .. ' sessions? ',
        },
        actions = {
          ['default'] = function(selected)
            if not selected or selected[1] ~= 'Yes' then
              return
            end

            for _, session in ipairs(sessions) do
              vim.fn.delete(session.path)
              -- extra user commands and shada files auto-session keeps next to a session
              vim.fn.delete((session.path:gsub('%.vim$', 'x.vim')))
              vim.fn.delete(session.path .. '.shada')
            end
            vim.notify('Deleted ' .. #sessions .. ' sessions', vim.log.levels.INFO)
          end,
        },
      })
    end

    -- session picker for <leader>ss. same as auto-session's fzf-lua picker , plus
    -- a grayed out <C-d> hint as fzf's header , which sits under the results.
    -- the leading newline leaves a blank line between the two. auto-session's own picker can't take extra fzf
    -- options , hence this one.
    local function search_sessions()
      local lib = require 'auto-session.lib'

      local function list_sessions()
        return lib.get_session_list(auto_session.get_root_dir())
      end

      -- fzf only hands back the display name , so look the session up by it
      local function find_session(selected)
        if not selected or not selected[1] then
          return nil
        end
        for _, session in ipairs(list_sessions()) do
          if session.display_name == selected[1] then
            return session
          end
        end
      end

      require('fzf-lua').fzf_exec(function(fzf_cb)
        for _, session in ipairs(list_sessions()) do
          fzf_cb(session.display_name)
        end
        fzf_cb()
      end, {
        prompt = '> ',
        winopts = { title = ' Sessions ' },
        -- no fzf-lua actions header , ours replaces it
        headers = false,
        fzf_opts = {
          ['--header'] = '\n<C-d> delete session',
        },
        fzf_colors = {
          ['header'] = { 'fg', 'Comment' },
        },
        actions = {
          ['default'] = function(selected)
            local session = find_session(selected)
            if not session then
              return
            end
            -- deferred like auto-session's picker does , loading right away
            -- breaks sessions that have terminals in them
            vim.defer_fn(function()
              auto_session.autosave_and_restore(session.session_name)
            end, 50)
          end,
          ['ctrl-d'] = {
            fn = function(selected)
              local session = find_session(selected)
              if session then
                auto_session.delete_session_file(session.path, session.display_name)
              end
            end,
            reload = true,
          },
        },
      })
    end

    vim.keymap.set('n', '<leader>sq', function()
      auto_session.save_session()
    end, { desc = '[S]ession [Q]uicksave(CWD)' })

    vim.keymap.set('n', '<leader>ss', search_sessions, { desc = '[S]earch [S]essions' })

    vim.keymap.set(
      'n',
      '<leader>sd',
      delete_session_with_notification,
      { desc = '[S]ession [D]elete (CWD)' }
    )

    vim.keymap.set('n', '<leader>sD', delete_all_sessions, { desc = '[S]ession [D]elete all' })
  end,
}
