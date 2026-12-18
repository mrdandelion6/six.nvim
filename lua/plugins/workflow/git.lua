return {
  -- gitsigns left of line numbers to indicate file modification
  {
    'lewis6991/gitsigns.nvim',
    opts = {
      signs = {
        add = { text = '+' },
        change = { text = '~' },
        delete = { text = '_' },
        topdelete = { text = '‾' },
        changedelete = { text = '~' },
      },
      on_attach = function(bufnr)
        local gitsigns = require 'gitsigns'

        local function map(mode, l, r, opts)
          opts = opts or {}
          opts.buffer = bufnr
          vim.keymap.set(mode, l, r, opts)
        end

        -- navigation
        map('n', ']c', function()
          if vim.wo.diff then
            vim.cmd.normal { ']c', bang = true }
          else
            gitsigns.nav_hunk 'next'
          end
        end, { desc = 'Jump to next git [c]hange' })
        map('n', '[c', function()
          if vim.wo.diff then
            vim.cmd.normal { '[c', bang = true }
          else
            gitsigns.nav_hunk 'prev'
          end
        end, { desc = 'Jump to previous git [c]hange' })

        -- staging
        map('n', '<leader>gs', gitsigns.stage_hunk, { desc = 'git [s]tage hunk' })
        map('n', '<leader>gS', gitsigns.stage_buffer, { desc = 'git [S]tage buffer' })

        -- hard resetting stage
        map('n', '<leader>gr', gitsigns.reset_hunk, { desc = 'git [r]eset hunk' })
        map('n', '<leader>gR', gitsigns.reset_buffer, { desc = 'git [R]eset buffer' })

        -- diff
        map('n', '<leader>gh', gitsigns.preview_hunk, { desc = 'git preview [h]unk' })
        map('n', '<leader>gd', gitsigns.diffthis, { desc = 'git [d]iff against index' })
        map('n', '<leader>gD', function()
          gitsigns.diffthis '@'
        end, { desc = 'git [D]iff against last commit' })

        -- blame
        map('n', '<leader>gb', gitsigns.blame_line, { desc = 'git [b]lame line' })
        map(
          'n',
          '<leader>gB',
          gitsigns.toggle_current_line_blame,
          { desc = '[T]oggle git show [b]lame line' }
        )
      end,
    },
  },

  -- vim fugitive for repo level git control
  {
    'tpope/vim-fugitive',
    cmd = { 'G', 'Git', 'Gdiffsplit', 'Gread', 'Gwrite', 'Ggrep', 'GMove', 'GDelete', 'GBrowse' },
    keys = {
      { '<leader>gg', '<cmd>G<cr>', desc = 'Fugitive Status' },
      { '<leader>gc', '<cmd>Git commit<cr>', desc = 'git [c]ommit' },
      { '<leader>gp', '<cmd>Git push<cr>', desc = 'git [p]ush' },
      {
        '<leader>gl',
        function()
          require('core.git_checks').pick()
        end,
        desc = 'git [l]ist my repos and their state',
      },
      {
        '<leader>gt',
        function()
          require('core.git_checks').pick 'tools'
        end,
        desc = 'git list my [t]ools and their state',
      },
    },
    init = function()
      -- open the :G status split 10 lines tall (same as :Hr 10). only once per
      -- window, so a manual resize isn't undone when the status refreshes, and
      -- not when it's the only window (e.g. :G from an empty nvim)
      vim.api.nvim_create_autocmd('FileType', {
        group = vim.api.nvim_create_augroup('FugitiveStatusHeight', { clear = true }),
        pattern = 'fugitive',
        callback = function()
          if vim.w.fugitive_sized or vim.fn.winnr '$' == 1 then
            return
          end
          vim.w.fugitive_sized = true
          vim.cmd 'horizontal resize 10'
        end,
      })

      -- <CR> in the status opens the file in the window you came from even when
      -- that's a terminal. fugitive itself never picks a terminal window: it
      -- jumps to the next normal one, or splits under the status if there's none
      vim.api.nvim_create_autocmd('FileType', {
        group = vim.api.nvim_create_augroup('FugitiveOpenInTerm', { clear = true }),
        pattern = 'fugitive',
        callback = function(ev)
          -- scheduled so it runs after fugitive has set its own buffer maps
          vim.schedule(function()
            if not vim.api.nvim_buf_is_valid(ev.buf) then
              return
            end
            vim.keymap.set('n', '<CR>', function()
              local prev = vim.fn.win_getid(vim.fn.winnr '#')
              local prev_buf = prev ~= 0 and vim.api.nvim_win_get_buf(prev)
              local orig = vim.fn.maparg('<Plug>fugitive:<CR>', 'n', false, true)
              if
                not prev_buf
                or prev == vim.api.nvim_get_current_win()
                or vim.bo[prev_buf].buftype ~= 'terminal'
                or vim.wo[prev].winfixbuf
                or not orig.sid
              then
                vim.api.nvim_feedkeys(vim.keycode '<Plug>fugitive:<CR>', 'm', false)
                return
              end
              -- ask fugitive for the open command (needs the status cursor),
              -- then run it from the terminal window
              local cmd = vim.fn.call(('<SNR>%d_GF'):format(orig.sid), { 'edit' })
              if cmd ~= '' then
                vim.api.nvim_set_current_win(prev)
                vim.cmd(cmd)
              end
            end, { buffer = ev.buf, nowait = true, desc = 'Open file (last window, terminals too)' })
          end)
        end,
      })
    end,
  },
}
