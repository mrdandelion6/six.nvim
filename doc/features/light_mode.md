# light mode

the config has two looks: dark (catppuccin mocha , the original) and light (catppuccin latte , for a white terminal background). the light one keeps the same groupings as the dark one (variables , functions , keywords , strings ...) , just in darker colors that read well on white.

## switching

- `:Theme` toggles , `:Theme light` / `:Theme dark` picks one.
- in wezterm , `ctrl+shift+o` switches the window and every nvim running in it (tmux panes too) , through each nvim's server socket. `ctrl+shift+b` only toggles a see-through background , and tells nvim with `set_transparent()` so the statusline drops its triangles (text can't fade like the blocks do).
- nvim follows `'background'` , so it starts in light mode when the terminal reports a light background , and `:set background=light` switches too.
- programs in nvim's terminals are told when `'background'` changes (dec mode 2031).
- claude code: wezterm's `ctrl+shift+o` also rewrites the custom claude theme `~/.claude/themes/wezterm.json` (picked as `custom:wezterm`) , light or dark. in light mode it sets the background behind your sent messages to white.

## where things are

- [switch.lua](../../lua/core/theme/switch.lua): the current mode , `set()` / `toggle()` , and `on_change()` for highlights that depend on the mode.
- [dark.lua](../../lua/core/theme/dark.lua): the dark palette. [light.lua](../../lua/core/theme/light.lua): the light one , with the same keys , so each name keeps its role (ex. `white` is the operator color , near black in light mode).
- [colorscheme.lua](../../lua/plugins/ui/colorscheme.lua): the syntax highlights , built from a palette. latte gets them from the light palette through catppuccin's `highlight_overrides`.

## adding a highlight that depends on the mode

`:colorscheme` clears every highlight group it doesn't define , so set yours through `on_change` , which runs it now and again after every switch:

```lua
require('core.theme.switch').on_change(function(colors, mode)
  vim.api.nvim_set_hl(0, 'MyBorder', { fg = colors.lighter_pink })
end)
```
