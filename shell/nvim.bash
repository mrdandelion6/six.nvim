# nvim.bash: shell setup for bash running inside a neovim :terminal. nvim links it to
# ~/.config/shell/nvim.bash on startup (core/links.lua) , and ~/.bashrc sources it:
#   [ -f ~/.config/shell/nvim.bash ] && . ~/.config/shell/nvim.bash
# outside neovim it returns right away , so a normal shell gets nothing from it.
# the fish version is nvim.fish
[ -n "${NVIM-}" ] || return 0

# tell neovim the directory (notify_nvim) whenever it changes , for the terminal's name
# in the statusline. runs before every prompt , so normal prompts just cost one string
# comparison
_notify_nvim_hook() {
    local status=$?
    if [[ $PWD != "${_last_pwd-}" ]]; then
        _last_pwd=$PWD
        notify_nvim
    fi
    return $status
}
PROMPT_COMMAND="_notify_nvim_hook${PROMPT_COMMAND:+;$PROMPT_COMMAND}"

# claude through the nvim_claude wrapper , which tells neovim when claude starts and
# quits and gives claude the nvim skill's prompt. only if nvim linked it (claude installed)
command -v nvim_claude >/dev/null 2>&1 && alias claude='nvim_claude'
