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

# claude through the nvim_claude wrapper , which tells neovim when claude starts and
# quits and gives claude the nvim skill's prompt. only if nvim linked it (claude installed)
if command -q nvim_claude
    alias claude nvim_claude
end
