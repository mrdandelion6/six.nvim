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

# tell neovim about ssh sessions , for the [user@host] in the winbar. the next prompt
# says when it's over , since ctrl-c at the password prompt would end the function early.
# not in pipes , those aren't sessions , or in scripts , which have no prompt
if status is-interactive
    function ssh --wraps ssh --description 'ssh , and tell neovim about the session'
        if isatty stdin; and isatty stdout
            set -g _nvim_ssh 1
            notify_nvim ssh-start $argv
        end
        command ssh $argv
    end
    function _nvim_ssh_exit --on-event fish_prompt --description 'tell neovim the ssh session is over'
        set -q _nvim_ssh; or return
        set -e _nvim_ssh
        notify_nvim ssh-exit
    end
end

# claude and agy through the nvim_agent wrapper , which tells neovim when they start
# and quit and gives claude the nvim skill's prompt. only if nvim linked it (one of
# them installed) , and each only if it's installed
if command -q nvim_agent
    command -q claude; and alias claude 'nvim_agent claude'
    command -q agy; and alias agy 'nvim_agent agy'
end
