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
    # back at the prompt , so the ssh session (see ssh below) is over
    if [[ -n ${_nvim_ssh-} ]]; then
        _nvim_ssh=
        notify_nvim ssh-exit
    fi
    return $status
}
PROMPT_COMMAND="_notify_nvim_hook${PROMPT_COMMAND:+;$PROMPT_COMMAND}"

# tell neovim about ssh sessions , for the [user@host] in the winbar. the hook above
# says when it's over , since ctrl-c at the password prompt would end this function early.
# not in pipes or in the background , those aren't sessions
ssh() {
    if [[ -t 0 && -t 1 && $BASH_SUBSHELL == 0 ]]; then
        _nvim_ssh=1
        notify_nvim ssh-start "$@"
    fi
    command ssh "$@"
}

# claude and agy through the nvim_agent wrapper , which tells neovim when they start
# and quit and gives claude the nvim skill's prompt. only if nvim linked it (one of
# them installed) , and each only if it's installed
if command -v nvim_agent >/dev/null 2>&1; then
    command -v claude >/dev/null 2>&1 && alias claude='nvim_agent claude'
    command -v agy >/dev/null 2>&1 && alias agy='nvim_agent agy'
fi
