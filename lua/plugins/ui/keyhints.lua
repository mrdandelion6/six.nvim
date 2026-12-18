return { -- useful plugin to show you pending keybinds.
  -- NOTE: have it in plugins/init.lua so it loads before other plugins, making it easier to document keybinds
  'folke/which-key.nvim',
  event = 'VimEnter',
  -- FIXME: currently when remapping 'i' to right movement , which-key adds a delay for executing commands. eg) di takes a second to have affect. probably conflicting with other operator commands
  opts = {
    icons = {
      -- set icon mappings to true if you have a Nerd Font
      mappings = vim.g.have_nerd_font,
      -- if you are using a nerd font: set icons.keys to an empty table which will use the
      -- default which-key.nvim defined Nerd Font icons, otherwise define a string table
      keys = vim.g.have_nerd_font and {} or {
        Up = '<Up> ',
        Down = '<Down> ',
        Left = '<Left> ',
        Right = '<Right> ',
        C = '<C-…> ',
        M = '<M-…> ',
        D = '<D-…> ',
        S = '<S-…> ',
        CR = '<CR> ',
        Esc = '<Esc> ',
        ScrollWheelDown = '<ScrollWheelDown> ',
        ScrollWheelUp = '<ScrollWheelUp> ',
        NL = '<NL> ',
        BS = '<BS> ',
        Space = '<Space> ',
        Tab = '<Tab> ',
        F1 = '<F1>',
        F2 = '<F2>',
        F3 = '<F3>',
        F4 = '<F4>',
        F5 = '<F5>',
        F6 = '<F6>',
        F7 = '<F7>',
        F8 = '<F8>',
        F9 = '<F9>',
        F10 = '<F10>',
        F11 = '<F11>',
        F12 = '<F12>',
      },
    },

    -- document existing key chains
    spec = {
      { '<leader>c', group = '[C]hat' },
      { '<leader>cc', group = '[C]laude' },
      { '<leader>ca', group = '[A]GY' },
      { '<leader>d', group = '[D]iagnose' },
      { '<leader>r', group = '[R]un Code' },
      { '<leader>f', group = '[F]ind' },
      { '<leader>a', group = '[A]ction', mode = { 'n', 'x' } },
      { '<leader>v', group = '[V]isual Multi' },
      { '<leader>s', group = '[S]ession' },
      { '<leader>w', group = '[W]orkspace' },
      { '<leader>t', group = '[T]oggle' },
      { '<leader>m', group = '[M]essage', mode = { 'n' } },
    },
  },
}
