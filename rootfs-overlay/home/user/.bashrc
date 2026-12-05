# My-OS Neo-Brutalist Interactive Bash Configuration
[ -z "$PS1" ] && return

shopt -s checkwinsize histappend
HISTSIZE=4000
HISTFILESIZE=8000
HISTCONTROL=ignoreboth

__myos_prompt_cmd() {
    local rc=$?
    if [ "$rc" -eq 130 ]; then
        __MYOS_ERR=" \[\e[1;33m\][INT 130]\[\e[0m\]"
    elif [ "$rc" -ne 0 ]; then
        __MYOS_ERR=" \[\e[1;31m\][ERR $rc]\[\e[0m\]"
    else
        __MYOS_ERR=""
    fi
}
PROMPT_COMMAND=__myos_prompt_cmd
PS1='\[\e[1;37m\]\u@\h\[\e[0m\] \[\e[1;34m\]\w\[\e[0m\]${__MYOS_ERR} \[\e[1;33m\]>\[\e[0m\] '

alias ls='ls --color=auto'
alias ll='ls -lah'
alias grep='grep --color=auto'
alias cls='clear'
alias ports='ss -tuln'
alias sysinfo='myos-sysinfo'
alias keys='myos-keys'
