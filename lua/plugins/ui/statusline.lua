return {
  'nvim-lualine/lualine.nvim',
  dependencies = { 'nvim-tree/nvim-web-devicons' },
  config = function()
    if not pcall(require, 'lualine') then
      return
    end

    -- STATUSLINE VS WINBAR PHILOSOPHY:
    -- this config uses a single global statusline at the bottom and per-window
    -- winbars at the top.
    --
    -- WINBAR (top of each window):
    --   - shows the filename/path for each individual buffer
    --   - provides local context
    --   - you always know what file you're looking at in each split
    --   - keeps information close to the content it describes
    --
    -- GLOBAL STATUSLINE (bottom, shared across all windows):
    --   - shows mode indicator (N/I/V/R with color coding)
    --   - shows git root directory (when in a git repo)
    --   - shows git branch, diff stats (right side)
    --   - shows cursor location (line/column)
    --   - does not show filename - this would be redundant with winbars and creates clutter
    --
    -- this separation keeps the global statusline clean and focused on editor-wide state
    -- (mode, git info, location) while winbars handle per-window context (filenames).
    -- the filename is intentionally omitted from lualine_c to avoid duplication.

    MOST_RECENT_PWD = vim.fn.expand '~/.config/nvim/bash/recent_pwd.txt'

    -- table of buf_num : bool
    -- keeps track if we already created
    local created_terminal_pwd_update = {}

    local function parse_terminal_request(request)
      -- the shell sends its directory with OSC 51 (shell/bin/notify_nvim):
      --    printf '\033]51;%s\007' "$PWD"
      -- vim.v.termrequest holds the whole sequence , "\27]51;" included. TermRequest
      -- fires for every OSC the terminal sends (ex. fish's OSC 7 and window titles) ,
      -- so anything that isn't OSC 51 returns nil and is ignored
      local pwd = request:match '^\27%]51;(.*)$'
      -- "agent:start;..." / "agent:exit" are for core/agents and "ssh:start;..." /
      -- "ssh:exit" for core/terminals , not a pwd
      if not pwd or pwd:match '^agent:' or pwd:match '^ssh:' then
        return nil
      end
      -- home as ~ , on linux (/home/me) and msys2 (/c/Users/me)
      pwd = pwd:gsub('^/home/[^/]+', '~'):gsub('^/%a/Users/[^/]+', '~')
      return pwd
    end

    local function create_terminal_pwd_update(buf)
      vim.b[buf].terminal_pwd = '' -- buffer local variable
      if not created_terminal_pwd_update[buf] then
        vim.api.nvim_create_autocmd({ 'TermRequest' }, {
          buffer = buf,
          callback = function()
            local pwd = parse_terminal_request(vim.v.termrequest)
            if pwd and vim.api.nvim_buf_is_valid(buf) then
              vim.b[buf].terminal_pwd = pwd -- store pwd in bufer local variable
              vim.api.nvim_buf_call(buf, function()
                vim.cmd 'redrawstatus!'
              end)
            end
          end,
        })
      end
      created_terminal_pwd_update[buf] = true
    end

    local function create_terminal_pwd_updates_for_all()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.bo[buf].buftype == 'terminal' and vim.api.nvim_buf_is_valid(buf) then
          create_terminal_pwd_update(buf)
        end
      end
    end

    local term_upd_group =
      vim.api.nvim_create_augroup('autoload_cmd_lualine_updates', { clear = true })

    vim.api.nvim_create_autocmd('TermOpen', {
      group = term_upd_group,
      callback = function(opts)
        create_terminal_pwd_update(opts.buf)
      end,
    })

    vim.api.nvim_create_autocmd('TermClose', {
      group = term_upd_group,
      callback = function(opts)
        created_terminal_pwd_update[opts.buf] = nil
      end,
    })

    vim.api.nvim_create_autocmd('VimEnter', {
      group = term_upd_group,
      callback = function()
        created_terminal_pwd_update = {}
        create_terminal_pwd_updates_for_all()
      end,
    })

    -- memory used by nvim + child processes, see MEMORY USAGE in core/utils.lua
    local utils = require 'core.utils'
    utils.start_mem_usage()

    local default_b = { fg = '#000000', bg = '#cccccc' }

    -- what a terminal shows instead of its buffer name: (claude) / (agy) and its
    -- folder for an agent started with <leader>cc / ca or nvim_agent (core/agents) , else the
    -- pwd the shell last sent (see TermRequest above) , else the folder it was
    -- started in
    local function terminal_label(buf, name)
      local agent_cwd = vim.b[buf].agent_cwd
      if agent_cwd then
        return '(' .. (vim.b[buf].agent or 'agent') .. ') ' .. vim.fn.fnamemodify(agent_cwd, ':~')
      end
      if vim.b[buf].terminal_pwd and vim.b[buf].terminal_pwd ~= '' then
        return vim.b[buf].terminal_pwd
      end
      -- the name is term://<folder>//<pid>:<cmd>. read it from the name , not
      -- the title , since programs (ex. claude) replace the title with their own
      return vim.api.nvim_buf_get_name(buf):match '^term://(.-)//' or name
    end

    -- section component to display the filename of buffer
    -- used for both global bar and local winbars
    local file_name = {
      'filename',
      path = 1,
      file_status = true,
      fmt = function(name) -- for terminal, display path of termrinal
        if vim.bo.buftype == 'terminal' then
          return terminal_label(vim.api.nvim_get_current_buf(), name)
        end
        return name
      end,
      padding = { left = 1, right = 1 },
    }

    -- create copy of file_name table with slight modifications
    local file_name_winbar = vim.deepcopy(file_name)
    file_name_winbar.color = { fg = '#364140', bg = 'NONE' }

    local theme = require 'core.theme.switch'

    -- [bufnr] before the name in each winbar , for :b / :bd and the <leader>ft /
    -- <leader>fc pickers. bold red in the current window , dimmed in the others
    local function buf_number(color)
      return {
        function()
          return '[' .. vim.api.nvim_get_current_buf() .. ']'
        end,
        color = color,
        padding = { left = 1, right = 0 },
      }
    end

    -- mic (or pause) icon next to [bufnr] while <leader>cd is dictating to this chat buffer
    local function dict_mic(color)
      return {
        function()
          return require('core.agents.dictate').icon()
        end,
        cond = function()
          return require('core.agents.dictate').target() == vim.api.nvim_get_current_buf()
        end,
        color = color,
        padding = { left = 1, right = 0 },
      }
    end

    -- [user@host] before the name while the terminal is in an ssh session
    -- (core/terminals.lua). lime green , dimmed in the other windows like [bufnr]
    local function ssh_session(color)
      return {
        function()
          local ssh = require('core.terminals').ssh(vim.api.nvim_get_current_buf())
          -- a lone % means something in a statusline
          return ssh and '[' .. ssh:gsub('%%', '%%%%') .. ']' or ''
        end,
        color = color,
        padding = { left = 1, right = 0 },
      }
    end

    local function lerp_rgb(a, b, t)
      local r = math.floor(a[1] + (b[1] - a[1]) * t + 0.5)
      local g = math.floor(a[2] + (b[2] - a[2]) * t + 0.5)
      local bl = math.floor(a[3] + (b[3] - a[3]) * t + 0.5)
      return string.format('#%02x%02x%02x', r, g, bl)
    end

    local has_meter_font = vim.fn.filereadable(vim.fn.expand '~/.local/share/fonts/SixNvimMono.ttf')
      == 1

    -- maps dB (-48..-18) to a dramatic vertically-centered bar across the
    -- statusline middle (-24 dB hits 80% width; silence is a matching gray bar)
    local function voice_meter_text()
      local st = require('core.agents.dictate').state()
      if not st then
        return ''
      end
      if st.state == 'transcribing' then
        return '…'
      end
      if st.state == 'paused' then
        return require('core.agents.dictate').icon()
      end
      local glyph = has_meter_font and '\u{e0f8}' or '▅'
      if st.silent then
        return glyph
      end
      local max_cols = math.max(10, vim.o.columns - 44)
      local t = math.max(0.02, math.min(1, ((st.db or -48) + 48) / 30))
      local full = math.max(1, math.floor(t * max_cols + 0.5))
      return string.rep(glyph, full)
    end

    -- green (-48 dB) -> yellow (-24 dB) -> red (-18 dB); silence is muted gray
    local function voice_meter_color(mode)
      local st = require('core.agents.dictate').state()
      if not st then
        return { fg = '#6c7086', bg = 'NONE' }
      end
      local light = mode == 'light'
      if st.state == 'transcribing' or st.state == 'paused' then
        return { fg = light and '#b58900' or '#facc15', bg = 'NONE' }
      end
      if st.silent then
        return { fg = light and '#9ca0b0' or '#585b70', bg = 'NONE' }
      end
      local green = light and { 22, 163, 74 } or { 74, 222, 128 }
      local yellow = light and { 202, 138, 4 } or { 250, 204, 21 }
      local red_c = light and { 220, 38, 38 } or { 239, 68, 68 }
      local db = st.db or -60
      local fg
      if db <= -24 then
        local t = math.max(0, math.min(1, (db + 48) / 24))
        fg = lerp_rgb(green, yellow, t)
      else
        local t = math.max(0, math.min(1, (db + 24) / 6))
        fg = lerp_rgb(yellow, red_c, t)
      end
      return { fg = fg, bg = 'NONE' }
    end

    local function winbar_config(color, ssh_color)
      return {
        lualine_a = {},
        lualine_b = {},
        lualine_c = {
          buf_number(color),
          dict_mic(color),
          ssh_session(ssh_color),
          file_name_winbar,
        },
        lualine_x = {},
        lualine_y = {},
        lualine_z = {},
      }
    end

    -- the whole setup runs again after a light / dark switch (core/theme/switch.lua) ,
    -- since the theme table below is built from the palette
    theme.on_change(function(colors, mode)
      -- LIGHT MODE: black text on the white background , and white text on the
      -- darker mode colors. dark mode keeps white text and black on the mode colors
      local text = mode == 'light' and '#000000' or '#ffffff'
      local on_mode = mode == 'light' and '#ffffff' or '#000000'
      local mem_low = mode == 'light' and colors.grey or default_b.bg
      -- the triangles between the blocks are text , which stays solid in a
      -- see-through wezterm (ctrl+shift+b) while the blocks fade , so they're left
      -- out then
      local function triangle(glyph)
        return theme.transparent and '' or glyph
      end
      -- dark mode with a see-through wezterm: the winbar's dark file name and dimmed
      -- [bufnr] are hard to read against what shows through , so they get lighter
      local dark_see_through = mode == 'dark' and theme.transparent
      file_name_winbar.color = { fg = dark_see_through and '#b8c0cc' or '#364140', bg = 'NONE' }
      local inactive_bufnr = dark_see_through and '#c0667e' or '#80394b'
      -- lime so it pops next to the red [bufnr] , darker on a white background
      local ssh_lime = mode == 'light' and '#4c9a00' or '#a6ff00'
      local inactive_ssh = dark_see_through and '#8fc93a' or '#5f8f1a'
      local diff = mode == 'light'
          and { added = '#4e8a1e', modified = '#1f6fbf', removed = '#d43a39' }
        or { added = '#98be65', modified = '#51afef', removed = '#ff6c6b' }

      require('lualine').setup {
        options = {
          component_separators = '',
          section_separators = '',
          globalstatus = true, -- this allows the bar to split in the middle
          theme = {
            normal = {
              a = { fg = on_mode, bg = colors.pink }, -- pink for normal
              b = default_b,
              c = { fg = text, bg = 'NONE' },
              y = { fg = colors.pink, bg = 'NONE' },
            },
            insert = {
              a = { fg = on_mode, bg = colors.teal }, -- teal for insert
              b = default_b,
              c = { fg = text, bg = 'NONE' },
              y = { fg = colors.teal, bg = 'NONE' },
            },
            visual = {
              a = { fg = on_mode, bg = colors.lighter_blue }, -- light blue for visual
              b = default_b,
              c = { fg = text, bg = 'NONE' },
              y = { fg = colors.lighter_blue, bg = 'NONE' },
            },
            replace = {
              a = { fg = on_mode, bg = colors.light_red }, -- light red for replace
              b = default_b,
              c = { fg = text, bg = 'NONE' },
              y = { fg = red, bg = 'NONE' },
            },
            terminal = {
              a = { fg = on_mode, bg = colors.light_orange }, -- light orange for terminal
              b = default_b,
              c = { fg = text, bg = 'NONE' },
              y = { fg = colors.light_orange, bg = 'NONE' },
            },
          },
        },
        sections = {
          lualine_a = {
            {
              'mode',
              fmt = function(str)
                return str:sub(1, 1) -- show only first letter of mode
              end,
              padding = { left = 1, right = 1 },
              separator = {
                right = (function()
                  local root = vim.g.git_root
                  local sep = (root == '') and '' or ''
                  return triangle(sep)
                end)(),
              },
            },
          },

          lualine_b = {
            {
              separator = { right = triangle '' },
              padding = { left = 1, right = 1 },
              function()
                return vim.g.git_root or ''
              end,
              -- shown for any buffer in a repo (files, terminals, fugitive, ...),
              -- same as the branch on the right. see get_git_root in core/utils.lua
              cond = function()
                return (vim.g.git_root or '') ~= ''
              end,
            },
          },

          -- uncomment this to display file name of current buffer at bottom. i
          -- don't have this to avoid clutter.. the file names are shown at the
          -- winbar at the top.
          lualine_c = {
            -- file_name,
            {
              -- memory used by nvim + child processes, right after the repo title
              utils.mem_usage,
              -- color by usage: light gray < 1.5G < yellow < 2G < orange < 2.5G < red < 3G < strong red
              color = function()
                local gb = (utils.mem_usage_kb() or 0) / 1024 / 1024
                local fg = gb < 1.5 and mem_low -- same light gray as the repo title
                  or gb < 2 and colors.yellow
                  or gb < 2.5 and colors.light_orange
                  or gb < 3 and colors.light_red
                  or colors.danger_red
                return { fg = fg, bg = 'NONE' }
              end,
              padding = { left = 1, right = 1 },
              cond = function()
                return utils.mem_usage() ~= ''
              end,
            },
            {
              -- live voice meter while <leader>cd dictation is running
              voice_meter_text,
              color = function()
                return voice_meter_color(mode)
              end,
              padding = { left = 1, right = 1 },
              cond = function()
                return require('core.agents.dictate').state() ~= nil
              end,
            },
          },

          lualine_x = {},
          lualine_y = {
            {
              'diff',
              symbols = { added = ' ', modified = ' ', removed = ' ' },
              diff_color = {
                added = { fg = diff.added }, -- green
                modified = { fg = diff.modified }, -- blue
                removed = { fg = diff.removed }, -- red
              },
              cond = function()
                return vim.b.gitsigns_status_dict ~= nil
              end,
            },
            {
              'branch',
              icon = '',
            },
          },
          lualine_z = {
            {
              separator = { left = triangle '' },
              'location', -- show line/column numbers
              padding = { left = 1, right = 1 },
            },
          },
        },
        inactive_sections = {
          lualine_c = {
            {
              'filename',
              path = 1,
              file_status = true,
              fmt = function(name) -- for terminal, display path of termrinal
                if vim.bo.buftype == 'terminal' then
                  return terminal_label(vim.api.nvim_get_current_buf(), name)
                end
                return name
              end,
              padding = { left = 1, right = 1 },
            },
          },
        },
        winbar = winbar_config(
          { fg = colors.vibrant_red, bg = 'NONE', gui = 'bold' },
          { fg = ssh_lime, bg = 'NONE', gui = 'bold' }
        ),
        inactive_winbar = winbar_config(
          { fg = inactive_bufnr, bg = 'NONE', gui = 'bold' },
          { fg = inactive_ssh, bg = 'NONE', gui = 'bold' }
        ),
      }
    end)
    vim.opt.termguicolors = true
  end,
}
