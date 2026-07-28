#!/bin/bash
c_reset=$'\e[0m'
c_bold=$'\e[1m'
c_dim=$'\e[2m'
c_red=$'\e[31m'
c_green=$'\e[32m'
c_cyan=$'\e[36m'

owner_repo="morris-frank/config"
branch="feat/very-long-branch-name-here"
age_label="5h ago"
mine=1
dirty=1
reason="recent"

org="${owner_repo%%/*}"
repo="${owner_repo#*/}"
repo_col="${c_dim}${org}/${c_reset}${c_bold}${repo}${c_reset}"
pad_repo=$(( 35 - ${#owner_repo} ))
(( pad_repo < 1 )) && pad_repo=1
repo_col="${repo_col}$(printf '%*s' "$pad_repo" '')"

if [[ "$age_label" == *s\ ago ]] || [[ "$age_label" == *m\ ago ]] || [[ "$age_label" == *h\ ago ]]; then
  age_color=$'\e[38;5;114m'
elif [[ "$age_label" == *d\ ago ]]; then
  age_color=$'\e[38;5;214m'
elif [[ "$age_label" == *w\ ago ]]; then
  age_color=$'\e[38;5;203m'
else
  age_color=$'\e[38;5;245m'
fi
pad_age=$(( 13 - ${#age_label} ))
(( pad_age < 1 )) && pad_age=1
age_col="${age_color}${age_label}${c_reset}$(printf '%*s' "$pad_age" '')"

status_len=0
status_col=""
if ((mine == 1)); then
  status_col+="${c_green}mine${c_reset} "
  ((status_len += 5))
fi
if ((dirty == 1)); then
  status_col+="${c_red}${c_bold}dirty${c_reset} "
  ((status_len += 6))
fi
if [[ "$reason" == stale ]]; then
  status_col+="${c_dim}stale${c_reset} "
  ((status_len += 6))
fi
pad_status=$(( 18 - status_len ))
(( pad_status < 1 )) && pad_status=1
status_col="${status_col}$(printf '%*s' "$pad_status" '')"

if (( ${#branch} > 18 )); then
  branch_disp="${branch:0:17}…"
else
  branch_disp="$branch"
fi
branch_col="${c_cyan}${branch_disp}${c_reset}"

display="${repo_col}${age_col}${status_col}${branch_col}"
echo -e "$display"
