# Additions to the prompt that _p10k.zsh, which `p10k configure` regenerates, would lose.
# Sourced after it: its first act is to unset every POWERLEVEL9K_* parameter.

# Everything on the left. A right prompt is aligned to the terminal's width, so a resize
# strands the old copy as garbage.
typeset -g POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(
  dir vcs bullet zmx bullet time
  command_execution_time virtualenv context  # each shows only when it applies
  newline
  prompt_char
)
typeset -g POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=()

# A grey bullet, padded: separates where you are, the session and the time.
prompt_bullet() { p10k segment -f 242 -t ' • ' }
instant_prompt_bullet() { prompt_bullet }

# zmx: the session this shell runs in, as a pill. Bold black on green inside a session, on
# dark red outside one. This style draws no backgrounds or separators, so the pill draws its
# own rounded ends. From the environment, so the instant prompt draws it too.
prompt_zmx() {
  local bg text
  if [[ -n $ZMX_SESSION ]]; then
    bg='#008000' text=${ZMX_SESSION//\%/%%}  # a name is text: -t would expand a % in it
  else
    bg='#7A2900' text=zmx
  fi
  p10k segment -t "%F{$bg}"$'\uE0B6'"%K{$bg}%F{0}%B $text %b%k%F{$bg}"$'\uE0B4'"%f"
}
instant_prompt_zmx() { prompt_zmx }

(( ! $+functions[p10k] )) || p10k reload
