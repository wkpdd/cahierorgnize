# The Oasis shell: sourced from /etc/bash.bashrc for every interactive bash.
# To opt out, put  export OS_BRAND_PLAIN_SHELL=1  at the top of ~/.bashrc.
[[ $- == *i* ]] || return 0
[[ -n ${OS_BRAND_PLAIN_SHELL:-} ]] && return 0

# Prompt
if command -v starship >/dev/null 2>&1; then
  export STARSHIP_CONFIG=${STARSHIP_CONFIG:-$([[ -f ~/.config/starship.toml ]] && echo ~/.config/starship.toml || echo /etc/starship.toml)}
  eval "$(starship init bash)"
fi

# Jump to folders you use: `z myos`, `zi` to pick from a list
command -v zoxide >/dev/null 2>&1 && eval "$(zoxide init bash)"

# Ctrl+R: fuzzy history. Ctrl+T: pick a file. Alt+C: jump into a folder.
for f in /usr/share/doc/fzf/examples/key-bindings.bash /usr/share/bash-completion/completions/fzf; do
  [[ -f $f ]] && . "$f"
done
export FZF_DEFAULT_OPTS="--height 45% --layout reverse --border rounded --info inline \
  --color fg:#E9F2EF,bg:-1,hl:#F28A52,fg+:#E9F2EF,bg+:#1B4740,hl+:#F28A52,info:#9FBDB6,prompt:#3FB3A2,pointer:#F28A52,marker:#3FB3A2,spinner:#3FB3A2,header:#9FBDB6,border:#24504A"
command -v fdfind >/dev/null 2>&1 && export FZF_DEFAULT_COMMAND="fdfind --type f --hidden --exclude .git --exclude node_modules"

# Friendlier listings and viewers (the originals stay reachable as \ls, command cat ...)
if command -v eza >/dev/null 2>&1; then
  alias ls='eza --group-directories-first'
  alias ll='eza -l --git --group-directories-first --time-style=relative'
  alias la='eza -la --git --group-directories-first --time-style=relative'
  alias lt='eza --tree --level=2 --group-directories-first'
fi
command -v batcat >/dev/null 2>&1 && alias bat='batcat'
command -v fdfind >/dev/null 2>&1 && alias fd='fdfind'
export BAT_THEME="ansi"
export MANPAGER="sh -c 'col -bx | batcat -l man -p'"
command -v batcat >/dev/null 2>&1 || unset MANPAGER

# `h47 go <project>` changes this shell's folder, so it has to be a function.
h47() {
  case ${1:-} in
    go | cd)
      local dir
      dir=$(command h47 path "${@:2}") && [[ -n $dir ]] && cd "$dir" || return
      ;;
    *) command h47 "$@" ;;
  esac
}
complete -W "status projects go open sync new clone update gpu sys port kill find serve theme apps docker clean ask lab note help" h47
