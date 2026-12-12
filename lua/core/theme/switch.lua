-- LIGHT / DARK MODE
--
-- the editor has two looks:
--   dark  : catppuccin mocha + core/theme/dark.lua (the original look)
--   light : catppuccin latte + core/theme/light.lua (for a white terminal background)
--
-- the mode follows 'background' , so nvim starts in light mode when the terminal
-- reports a light background. wezterm's ctrl+shift+o / ctrl+shift+b switch a running
-- nvim by calling `set()` over its server socket , and `:Theme` switches by hand.
-- programs in nvim's terminals (ex. claude code with its `auto` theme) are told when
-- 'background' changes (dec mode 2031) , so they switch along with it.
local M = {}

M.mode = 'dark'

local palettes = { dark = 'core.theme.dark', light = 'core.theme.light' }
local colorschemes = { dark = 'catppuccin-mocha', light = 'catppuccin-latte' }

local hooks = {}

-- the palette for the current mode , same keys in both
function M.colors()
  return require(palettes[M.mode])
end

function M.colorscheme()
  return colorschemes[M.mode]
end

function M.is_light()
  return M.mode == 'light'
end

-- fn(colors , mode) sets the highlights / ui that depend on the mode. runs now , and
-- again after every colorscheme load , since :colorscheme clears every highlight
-- group it doesn't define itself
function M.on_change(fn)
  table.insert(hooks, fn)
  fn(M.colors(), M.mode)
end

local function run_hooks()
  for _, fn in ipairs(hooks) do
    local ok, err = pcall(fn, M.colors(), M.mode)
    if not ok then
      vim.notify('theme hook failed: ' .. err, vim.log.levels.WARN)
    end
  end
end

-- switch to 'light' or 'dark'. the ColorScheme autocmd below runs the hooks
function M.set(mode)
  if mode ~= 'light' and mode ~= 'dark' then
    error("theme mode must be 'light' or 'dark' , got " .. tostring(mode))
  end
  M.mode = mode
  if vim.o.background ~= mode then
    vim.o.background = mode
  end
  if vim.g.colors_name ~= M.colorscheme() then
    vim.cmd.colorscheme(M.colorscheme())
  end
end

function M.toggle()
  M.set(M.is_light() and 'dark' or 'light')
end

-- whether the terminal background is see-through. wezterm's ctrl+shift+b sets it , for
-- hooks that draw differently then (ex. the statusline drops its triangles)
M.transparent = false

function M.set_transparent(on)
  M.transparent = on and true or false
  -- load the colorscheme again , so the hooks start from catppuccin's own colors
  -- (ex. the line numbers go back to normal when it turns off)
  vim.cmd.colorscheme(M.colorscheme())
end

function M.setup()
  -- by now nvim has asked the terminal for its background color (osc 11)
  M.mode = vim.o.background == 'light' and 'light' or 'dark'

  local group = vim.api.nvim_create_augroup('core_theme', { clear = true })
  vim.api.nvim_create_autocmd('ColorScheme', {
    group = group,
    -- scheduled , so it runs after plugins' own ColorScheme autocmds (ex. ccc.nvim
    -- puts back its default CccFloatBorder) instead of being undone by them
    callback = function()
      vim.schedule(run_hooks)
    end,
  })
  -- a late osc 11 answer from the terminal , or `:set background=light`
  vim.api.nvim_create_autocmd('OptionSet', {
    group = group,
    pattern = 'background',
    nested = true, -- so the colorscheme load fires ColorScheme
    callback = function()
      if vim.o.background ~= M.mode then
        M.set(vim.o.background)
      end
    end,
  })

  vim.api.nvim_create_user_command('Theme', function(opts)
    if opts.args == '' then
      M.toggle()
    else
      M.set(opts.args)
    end
  end, {
    nargs = '?',
    complete = function()
      return { 'light', 'dark' }
    end,
    desc = 'Switch light / dark mode (no argument toggles)',
  })
end

return M
