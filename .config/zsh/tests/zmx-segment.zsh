#!/usr/bin/env -S zsh -f
# Behaviour of the prompt additions in ~/.config/zsh/prompt.zsh, on top of _p10k.zsh.
# A stub p10k records the segment each call would draw.
emulate -L zsh
local fails=0
typeset -a drawn
p10k() { [[ $1 == segment ]] && drawn=("${@:2}") }
source ~/.config/zsh/_p10k.zsh
source ~/.config/zsh/prompt.zsh

check() { # name, expected, actual
  [[ $3 == $2 ]] && print "ok   $1" || { print "FAIL $1\n     want: ${(q)2}\n     got:  ${(q)3}"; (( fails++ )) }
}

pill() { # bg, text: a rounded pill, bold black on bg
  print -rn -- "%F{$1}"$'\uE0B6'"%K{$1}%F{0}%B $2 %b%k%F{$1}"$'\uE0B4'"%f"
}

export ZMX_SESSION=zmux.3
prompt_zmx
check "a session shows its name on green" "-t $(pill '#008000' zmux.3)" "$drawn"

ZMX_SESSION='100%.1'
prompt_zmx
check "a name is text, not prompt escapes" "-t $(pill '#008000' '100%%.1')" "$drawn"

unset ZMX_SESSION
prompt_zmx
check "no session says zmx on red" "-t $(pill '#7A2900' zmx)" "$drawn"

drawn=()
ZMX_SESSION=zmux.3 instant_prompt_zmx
check "the instant prompt draws it too" "-t $(pill '#008000' zmux.3)" "$drawn"

drawn=()
instant_prompt_bullet
check "a grey bullet, padded" "-f 242 -t  • " "$drawn"

check "the first line reads dir, git, bullet, zmx, bullet, time" \
  "dir vcs bullet zmx bullet time" "${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[1,6]}"
check "the second line is the prompt char" \
  "newline prompt_char" "${POWERLEVEL9K_LEFT_PROMPT_ELEMENTS[-2,-1]}"
check "no right prompt: it garbles on resize" "" "${POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS}"

exit $(( fails > 0 ))
