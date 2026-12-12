local theme = require 'core.theme.switch'

-- syntax / ui highlights on top of catppuccin , from a palette (core/theme/dark.lua or
-- core/theme/light.lua). both palettes have the same keys , so a group keeps its
-- role in both modes. see core/theme/switch.lua
local function custom_highlights(colors)
  return {
    CursorLineNr = { fg = colors.light_pink },
    ['@variable'] = { fg = colors.lightest_pink },
    ['@variable.builtin'] = { fg = colors.light_pink },
    ['@property'] = { fg = colors.lightest_pink },
    ['@field'] = { fg = colors.lightest_pink },
    ['@type.definition'] = { fg = colors.lightest_pink },
    ['@constant'] = { fg = colors.strong_purple },

    Function = { fg = colors.light_pink },
    ['@function'] = { fg = colors.light_pink },
    ['@function.builtin'] = { fg = colors.light_pink },
    ['@function.call'] = { fg = colors.light_pink },
    ['@keyword.operator'] = { fg = colors.light_pink },
    ['@constructor'] = { fg = colors.light_pink },

    ['@parameter'] = { fg = colors.strong_orange },
    ['@variable.parameter'] = { fg = colors.strong_orange },
    ['@keyword.return'] = { fg = colors.vibrant_pink },
    ['@lsp.type.enumMember'] = { fg = colors.light_yellow },

    Type = { fg = colors.light_red },
    ['@keyword.type'] = { fg = colors.vibrant_red },
    ['@type'] = { fg = colors.light_red },
    ['@type.builtin'] = { fg = colors.light_red },
    ['@type.builtin.c'] = { fg = colors.light_red },
    -- cpp
    ['@type.builtin.cpp'] = { fg = colors.light_red },

    -- TODO: figure out how to have different priority for class definition, declaration, and type
    -- ['@lsp.typemod.class.declaration.cpp'] = { fg = colors.light_pink },
    -- ['@lsp.typemod.class.definition.cpp'] = { fg = colors.light_pink },
    -- ['@lsp.typemod.class.globalScope.cpp'] = { fg = colors.light_pink },

    Keyword = { fg = colors.strong_purple },
    ['@keyword'] = { fg = colors.strong_purple },
    ['@keyword.function'] = { fg = colors.strong_purple },

    ['@keyword.import'] = { fg = colors.danger_red },
    ['@keyword.import.c'] = { fg = colors.danger_red },
    ['@keyword.import.cpp'] = { fg = colors.danger_red },
    ['@keyword.directive.cpp'] = { fg = colors.danger_red },
    ['@keyword.directive.define.c'] = { fg = colors.danger_red },
    ['@keyword.directive.define.cpp'] = { fg = colors.danger_red },

    ['@keyword.repeat'] = { fg = colors.light_purple },
    ['@keyword.conditional'] = { fg = colors.light_purple },

    ['@string'] = { fg = colors.lighter_red },
    ['@character'] = { fg = colors.lighter_red },

    ['@comment'] = { fg = colors.grey },
    ['@punctuation.bracket'] = { fg = colors.grey },

    ['@operator'] = { fg = colors.white },

    ['@boolean'] = { fg = colors.light_yellow },
    ['@number'] = { fg = colors.light_yellow },

    ['@module'] = { fg = colors.light_blue },

    -- latex (vimtex regex syntax , not treesitter). see `:h vimtex-syntax`
    -- and use `:Inspect` on any text to find its group name.
    texCmd = { fg = colors.light_pink }, -- \foo
    texCmdEnv = { fg = colors.strong_purple }, -- \begin \end
    texEnvArgName = { fg = colors.light_red }, -- {itemize}
    texCmdPart = { fg = colors.vibrant_pink }, -- \section
    texPartArgTitle = { fg = colors.lightest_pink, bold = true }, -- section title
    texCmdPackage = { fg = colors.danger_red }, -- \usepackage
    texCmdClass = { fg = colors.danger_red }, -- \documentclass
    texFileArg = { fg = colors.light_blue },
    texCmdRef = { fg = colors.strong_purple }, -- \ref \cite
    texRefArg = { fg = colors.light_blue }, -- {fig:foo}
    texOpt = { fg = colors.strong_orange }, -- [options]
    texArg = { fg = colors.lightest_pink },
    texCmdItem = { fg = colors.light_purple }, -- \item
    texMathZone = { fg = colors.light_yellow }, -- $...$ , equation , etc.
    texMathCmd = { fg = colors.light_pink }, -- \frac \sum
    texMathDelimZone = { fg = colors.grey }, -- the $ / \[ \] themselves
    texMathOper = { fg = colors.white },
    texDelim = { fg = colors.grey }, -- { } [ ]
    texComment = { fg = colors.grey, italic = true },
    texSpecialChar = { fg = colors.vibrant_red }, -- \\ ~ &
  }
end

return {
  {
    'catppuccin/nvim',
    name = 'catppuccin',
    priority = 1000,
    init = function()
      -- pallete:

      require('catppuccin').setup {
        transparent_background = true,
        float = {
          transparent = true,
          solid = false,
        },
        -- you can choose flavors:
        -- 'mocha' (dark), 'macchiato', 'frappe', 'latte' (light)
        flavour = 'mocha',
        -- dark mode (mocha , the original look). applies to every flavour
        custom_highlights = custom_highlights(require 'core.theme.dark'),
        -- LIGHT MODE: latte gets the same groups from the light palette
        highlight_overrides = {
          latte = custom_highlights(require 'core.theme.light'),
        },
      }
      -- catppuccin-mocha , or catppuccin-latte when nvim starts in light mode
      vim.cmd.colorscheme(theme.colorscheme())

      -- dark mode with a see-through wezterm (ctrl+shift+b): the line numbers are too
      -- dark to read against what shows through , so they get lighter
      theme.on_change(function(_, mode)
        if mode == 'dark' and theme.transparent then
          vim.api.nvim_set_hl(0, 'LineNr', { fg = '#9399b2' })
        end
      end)
    end,
  },
  {
    'mechatroner/rainbow_csv',
    event = 'BufReadPre',
    lazy = false,
    ft = { 'csv', 'tsv' },
  },
  {
    -- spawn color wheel for rgba text. useful for testing different hex codes
    -- and selecting colors directly inside neovim.
    'uga-rosa/ccc.nvim',
    lazy = false, -- make sure it loads right away
    config = function()
      require('ccc').setup()
      require('core.theme.switch').on_change(function(colors)
        vim.api.nvim_set_hl(0, 'CccFloatBorder', { fg = colors.lighter_pink, bg = 'NONE' })
      end)
      vim.api.nvim_create_user_command('Colorwheel', 'CccPick', { desc = 'Color wheel (ccc.nvim)' })
    end,
  },
}
