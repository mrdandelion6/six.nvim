# nvim.fish: shell setup for fish running inside a neovim :terminal. nvim links it to
# ~/.config/fish/conf.d/nvim.fish on startup (core/links.lua) , and fish sources everything
# in conf.d by itself. outside neovim it returns right away , so a normal shell gets
# nothing from it. the bash version is nvim.bash
set -q NVIM; or return

# tell neovim the directory (notify_nvim) whenever it changes , for the terminal's name
# in the statusline
function _notify_nvim_hook --on-variable PWD --description 'tell neovim our directory when it changes'
    notify_nvim
end
# once at startup , like the first prompt does in bash
notify_nvim

# claude and agy through the nvim_agent wrapper , which tells neovim when they start
# and quit and gives claude the nvim skill's prompt. only if nvim linked it (one of
# them installed) , and each only if it's installed
if command -q nvim_agent
    command -q claude; and alias claude 'nvim_agent claude'
    command -q agy; and alias agy 'nvim_agent agy'
end
