#!/usr/bin/env bash
# relink — make $HOME match this repo's home/ tree, via symlinks.
#
# No options, no subcommands, no prompts. Run it. It creates missing links,
# repoints wrong ones, backs up anything real it has to move aside, and prints
# a short report. Non-zero exit means something needs a human.
#
# The model, in full:
#   source     every file/symlink under <repo>/home, minus git-ignored paths,
#              minus noise (.git, __pycache__, *.pyc, .DS_Store, .gitignore).
#              A directory holding a .link-as-dir marker is linked whole and
#              not descended into.
#   target     $HOME/<path relative to home/>, except .local/bin/* which lands
#              in ~/bin with the final extension dropped (maurice.sh -> ~/bin/maurice).
#   .local/bin only executable files are linked, so non-exec helpers there
#              (.cli-common.sh, ui.py, ...) stay reachable via the repo only.
set -euo pipefail

# Follow the symlink chain: this script is itself one of the links it manages.
self=${BASH_SOURCE[0]:-$0}
while [[ -L $self ]]; do
  d=$(cd -- "$(dirname -- "$self")" && pwd -P)
  self=$(readlink -- "$self")
  [[ $self == /* ]] || self=$d/$self
done
repo=$(cd -- "$(dirname -- "$self")/../../.." && pwd -P)
home=$repo/home
backups=$repo/backups/$(date +%Y%m%d-%H%M%S)

[[ -d $home ]] || { printf 'relink: no home/ tree at %s\n' "$repo" >&2; exit 1; }

# --- collect sources, NUL-delimited so spaces in paths survive ---------------
prune=()
while IFS= read -r -d '' marker; do
  prune+=(-path "${marker%/.link-as-dir}" -prune -o)
done < <(find "$home" ! -path '*/.git/*' -name .link-as-dir -print0)

collect() {
  # whole-directory links first, then everything not pruned into
  while IFS= read -r -d '' marker; do
    printf '%s\0' "${marker%/.link-as-dir}"
  done < <(find "$home" ! -path '*/.git/*' -name .link-as-dir -print0)
  find "$home" \
    \( -name __pycache__ -o -name .git -o -path '*/.git/*' -o -name '*.pyc' \) -prune -o \
    ${prune+"${prune[@]}"} \
    \( -type f -o -type l \) \
    ! -name .DS_Store ! -name .gitignore ! -name .link-as-dir -print0
}

# Newline-delimited sets, not associative arrays: macOS ships bash 3.2.
ignored=$'\n'
while IFS= read -r p; do ignored+="$repo/$p"$'\n'; done < <(
  [[ -d $repo/.git ]] || exit 0
  collect | tr '\0' '\n' | sed "s|^$repo/||" |
    git -C "$repo" check-ignore --stdin 2>/dev/null || true
)

# --- derive targets, refusing to guess when two sources want one target ------
owners=$'\n'                                        # lines of "<tgtrel>\t<rel>"
pairs=()
problems=()
while IFS= read -r -d '' src; do
  [[ $ignored == *$'\n'"$src"$'\n'* ]] && continue
  rel=${src#"$home"/}
  tgtrel=$rel
  if [[ $rel == .local/bin/* && ! -d $src ]]; then
    [[ -x $src ]] || continue                       # non-exec helpers stay repo-only
    base=${rel##*/}
    [[ $base == *.* ]] && base=${base%.*}
    tgtrel=bin/$base
  fi
  claimant=""
  case $owners in
    *$'\n'"$tgtrel"$'\t'*) claimant=${owners#*$'\n'"$tgtrel"$'\t'}; claimant=${claimant%%$'\n'*} ;;
  esac
  if [[ -n $claimant ]]; then
    problems+=("$tgtrel: claimed by both $claimant and $rel — delete one")
    continue
  fi
  owners+="$tgtrel"$'\t'"$rel"$'\n'
  pairs+=("$tgtrel"$'\t'"$src")
done < <(collect)

# --- classify and act --------------------------------------------------------
ok=0 backedup=0
changes=()
while IFS=$'\t' read -r tgtrel src; do
  [[ -n $tgtrel ]] || continue                      # printf prints one empty line for no args
  rel=${src#"$home"/}
  tgt=$HOME/$tgtrel

  # A source that is itself a symlink must be relative and stay inside the repo.
  if [[ -L $src ]]; then
    lt=$(readlink -- "$src")
    if [[ $lt == /* ]]; then
      problems+=("$rel: source symlink is absolute -> $lt"); continue
    fi
    if ! res=$(cd -- "$(dirname -- "$src")" && cd -- "$(dirname -- "$lt")" 2>/dev/null && pwd -P); then
      problems+=("$rel: source symlink dangles -> $lt"); continue
    fi
    res=$res/$(basename -- "$lt")
    if [[ ! -e $res && ! -L $res ]]; then
      problems+=("$rel: source symlink dangles -> $lt"); continue
    fi
    if [[ $res != "$repo"/* ]]; then
      problems+=("$rel: source symlink escapes the repo -> $lt"); continue
    fi
  fi

  if [[ -L $tgt && $(readlink -- "$tgt") == "$src" ]]; then
    ok=$((ok + 1)); continue
  fi

  mkdir -p -- "$(dirname -- "$tgt")"
  if [[ -L $tgt ]]; then
    was=$(readlink -- "$tgt"); rm -- "$tgt"
    changes+=("fixed    $tgtrel  (was -> ${was/#$repo\//})")
  elif [[ -e $tgt ]]; then
    if [[ -f $tgt && -f $src ]] && cmp -s -- "$src" "$tgt"; then
      rm -- "$tgt"
      changes+=("linked   $tgtrel  (identical copy removed)")
    else
      mkdir -p -- "$(dirname -- "$backups/$tgtrel")"
      mv -- "$tgt" "$backups/$tgtrel"
      changes+=("replaced $tgtrel  (backed up)")
      backedup=1
    fi
  else
    changes+=("created  $tgtrel")
  fi
  ln -s -- "$src" "$tgt"
done < <(printf '%s\n' ${pairs+"${pairs[@]}"} | LC_ALL=C sort)

# --- report ------------------------------------------------------------------
total=$((ok + ${#changes[@]}))
printf 'relink  %s -> %s\n' "${home/#$HOME/~}" "$HOME"
printf '  %d links: %d ok, %d changed, %d need a human\n' \
  "$total" "$ok" "${#changes[@]}" "${#problems[@]}"

n=0
for c in ${changes+"${changes[@]}"}; do ((n++ < 5)) && printf '  %s\n' "$c"; done
((${#changes[@]} > 5)) && printf '  ... and %d more changed\n' "$((${#changes[@]} - 5))"
((backedup)) && printf '  backups in %s\n' "${backups#"$repo"/}"

if ((${#problems[@]})); then
  printf 'needs a human:\n' >&2
  printf '  %s\n' "${problems[@]}" >&2
  exit 1
fi
printf '  all %d links healthy\n' "$total"
