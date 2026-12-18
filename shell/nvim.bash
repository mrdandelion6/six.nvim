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

# claude and agy through the nvim_agent wrapper , which tells neovim when they start
# and quit and gives claude the nvim skill's prompt. only if nvim linked it (one of
# them installed) , and each only if it's installed
if command -v nvim_agent >/dev/null 2>&1; then
    command -v claude >/dev/null 2>&1 && alias claude='nvim_agent claude'
    command -v agy >/dev/null 2>&1 && alias agy='nvim_agent agy'
fi
