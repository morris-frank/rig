#!/usr/bin/env bash

set -euo pipefail

resolve_script_dir() {
	local source="${BASH_SOURCE[0]:-$0}"
	while [[ -L "$source" ]]; do
		local dir
		dir="$(cd "$(dirname "$source")" && pwd)"
		source="$(readlink "$source")"
		[[ "$source" == /* ]] || source="$dir/$source"
	done
	cd "$(dirname "$source")" && pwd
}

SCRIPT_DIR="$(resolve_script_dir)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
BACKUP_ROOT="$REPO_ROOT/backups"
HOME_ROOT="$REPO_ROOT/home"
REPO_URL="${MAURICE_REPO_URL:-https://github.com/morris-frank/.config.git}"
INSTALL_DIR="${MAURICE_HOME:-$HOME/.config/maurice}"
# shellcheck source=_cli-common.sh
source "$SCRIPT_DIR/_cli-common.sh"

usage() {
	cat <<'EOF'
Usage:
  maurice
  maurice doctor [all|zsh|brew|bins|links|ui]
  maurice investigate [bins]
  maurice bootstrap [--link]
  maurice add <file>
  maurice links list
  maurice links apply
  maurice bins list
  maurice bins apply
EOF
}

canonicalize_path() {
	local input_path="$1"
	local dir base

	dir="$(cd "$(dirname "$input_path")" && pwd -P)"
	base="$(basename "$input_path")"
	printf '%s/%s\n' "$dir" "$base"
}

is_ignored_source() {
	local source_path="$1"
	local canonical_path canonical_rel

	canonical_path="$(canonicalize_path "$source_path")"
	case "$canonical_path" in
		"$REPO_ROOT"/*)
			canonical_rel="${canonical_path#$REPO_ROOT/}"
			if [[ -n "$(git -C "$REPO_ROOT" ls-files -ci --exclude-standard --cached --others -- "$canonical_rel" 2>/dev/null)" ]]; then
				return 0
			fi
			;;
	esac

	return 1
}

iter_sources() {
	local scope="${1:-all}"
	local root

	case "$scope" in
		all) root="$HOME_ROOT" ;;
		bins) root="$HOME_ROOT/.local/bin" ;;
		*)
			echo "Unknown source scope: $scope" >&2
			exit 1
			;;
	esac

	while IFS= read -r source_path; do
		if ! is_ignored_source "$source_path"; then
			printf '%s\n' "$source_path"
		fi
	done < <(
		find -L "$root" \
			\( -path '*/__pycache__' -o -name '*.pyc' \) -prune -o \
			-type f ! -name '*.md' ! -name '.DS_Store' ! -name '.gitignore' ! -name '_cli-common.sh' -print
	) | sort -u
}

timestamp() {
	date +"%Y%m%d-%H%M%S"
}

hash_file() {
	shasum -a 256 "$1" | awk '{print $1}'
}

resolve_existing_path() {
	local input_path="$1"
	local dir base

	if [[ "$input_path" == /* ]]; then
		dir="$(cd "$(dirname "$input_path")" && pwd -P)"
	else
		dir="$(cd "$(dirname "$input_path")" && pwd -P)"
	fi
	base="$(basename "$input_path")"
	printf '%s/%s\n' "$dir" "$base"
}

confirm_explicit() {
	local prompt="$1"
	[[ -t 0 && -r /dev/tty ]] || {
		warn "Interactive confirmation required: $prompt"
		return 1
	}
	confirm "$prompt"
}

zshrc_doctor() {
	local missing=0
	local pnpm_home="${PNPM_HOME:-$HOME/Library/pnpm}"
	local mamba_root_prefix="${MAMBA_ROOT_PREFIX:-$HOME/mamba}"

	local bins=(
		brew
		eza
		bat
		fd
		rg
		fzf
		zoxide
		jq
		yq
		dust
		duf
		entr
		atuin
		delta
		mise
		micromamba
		gcloud
		psql
		cot
		cursor
	)

	echo "CLI tools"
	echo "---------"

	local bin
	for bin in "${bins[@]}"; do
		if command -v "$bin" >/dev/null 2>&1; then
			printf "✓ %-12s %s\n" "$bin" "$(command -v "$bin")"
		else
			printf "✗ %-12s missing\n" "$bin"
			missing=1
		fi
	done

	echo
	echo "Important paths"
	echo "---------------"

	local paths=(
		"$HOME/.local/bin"
		"/opt/homebrew/bin"
		"/opt/homebrew/opt/postgresql@15/bin"
		"$pnpm_home"
		"$mamba_root_prefix"
		"$HOME/.config/shell/env.zsh"
		"$HOME/.config/shell/secrets.zsh"
	)

	local path
	for path in "${paths[@]}"; do
		if [[ -e "$path" ]]; then
			printf "✓ %s\n" "$path"
		else
			printf "✗ %s\n" "$path"
			missing=1
		fi
	done

	echo
	echo "Shell integration"
	echo "-----------------"

	if command -v zoxide >/dev/null 2>&1; then
		echo "△ zoxide installed; shell hook cannot be verified from maurice"
	else
		echo "✗ zoxide unavailable"
		missing=1
	fi

	if command -v micromamba >/dev/null 2>&1; then
		if [[ -n "${CONDA_PREFIX:-}" ]]; then
			echo "✓ micromamba env active: $CONDA_PREFIX"
		else
			echo "△ micromamba installed, no env active in this process"
		fi
	else
		echo "✗ micromamba unavailable"
		missing=1
	fi

	if [[ $missing -eq 0 ]]; then
		echo
		echo "System looks sane."
	else
		echo
		echo "Some checks failed. The machine remains tragically physical."
		return 1
	fi
}

brew_health() {
	echo "== brew bundle check --global =="
	brew bundle check --global
}

iter_cli_sources() {
  find "$HOME_ROOT/.local/bin" -maxdepth 1 -type f \
    ! -name '*.md' \
    ! -name '*.txt' \
    ! -name '_cli-common.sh' \
    ! -name '_cli_ui.py' \
    -print | sort
}

cli_runtime_kind() {
  local source_path=$1
  case "$source_path" in
    *.sh) printf '%s\n' shell ;;
    *.py) printf '%s\n' python ;;
    *) printf '%s\n' other ;;
  esac
}

cli_ui_contract() {
  local source_path=$1 kind
  kind=$(cli_runtime_kind "$source_path")
  case "$kind" in
    shell)
      grep -Fq '_cli-common.sh' "$source_path" && printf '%s\n' shared-shell || printf '%s\n' custom-shell
      ;;
    python)
      grep -Fq '_cli_ui' "$source_path" && printf '%s\n' shared-python || printf '%s\n' custom-python
      ;;
    *)
      printf '%s\n' unmanaged
      ;;
  esac
}

doctor_cli_ui() {
  local status=0 source_path command_name kind ui_contract
  local shared_count=0 total_count=0

  if cli_has_gum; then
    ok "gum available: $("$GUM_BIN" --version)"
  else
    warn "gum not found on PATH"
    status=1
  fi

  while IFS= read -r source_path; do
    (( total_count += 1 ))
    kind=$(cli_runtime_kind "$source_path")
    ui_contract=$(cli_ui_contract "$source_path")
    command_name=$(basename "${source_path%.*}")
    case "$ui_contract" in
      shared-shell|shared-python)
        (( shared_count += 1 ))
        printf '%-16s %-8s %s\n' "$command_name" "$kind" "$ui_contract"
        ;;
      *)
        printf '%-16s %-8s %s\n' "$command_name" "$kind" "$ui_contract"
        status=1
        ;;
    esac
  done < <(iter_cli_sources)

  if [[ $shared_count -eq $total_count ]]; then
    ok "all $total_count managed CLIs are on the shared gum-backed UI path"
  else
    warn "$shared_count/$total_count managed CLIs use the shared gum-backed UI path"
  fi

  return "$status"
}

investigate_bins() {
  local source_path rel_path command_name target_path kind ui_contract
  printf '%-16s %-8s %-14s %s\n' "command" "kind" "ui" "source"
  while IFS= read -r source_path; do
    rel_path="${source_path#$REPO_ROOT/}"
    command_name=$(basename "${source_path%.*}")
    kind=$(cli_runtime_kind "$source_path")
    ui_contract=$(cli_ui_contract "$source_path")
    printf '%-16s %-8s %-14s %s\n' "$command_name" "$kind" "$ui_contract" "$rel_path"
  done < <(iter_cli_sources)
}

run_doctor() {
	local scope="${1:-all}"
	local status=0

	case "$scope" in
		all)
			echo "== zsh =="
			zshrc_doctor || status=$?
			echo
			echo "== brew =="
			brew_health || status=$?
			echo
			echo "== ui =="
			doctor_cli_ui || status=$?
			echo
			echo "== bins =="
			doctor_links bins || status=$?
			echo
			echo "== links =="
			doctor_links all || status=$?
			;;
		zsh)
			zshrc_doctor || status=$?
			;;
		brew)
			brew_health || status=$?
			;;
		bins)
			doctor_links bins || status=$?
			;;
		links)
			doctor_links all || status=$?
			;;
		ui)
			doctor_cli_ui || status=$?
			;;
		*)
			echo "Unknown doctor scope: $scope" >&2
			return 1
			;;
	esac

	return "$status"
}

add_tracked_file() {
	local input_path="${1:-}"
	local source_path rel_path tracked_path source_hash tracked_hash repo_hash

	[[ -n "$input_path" ]] || {
		echo "Usage: maurice add <file>" >&2
		return 1
	}

	[[ -e "$input_path" || -L "$input_path" ]] || {
		echo "Missing file: $input_path" >&2
		return 1
	}

	source_path="$(resolve_existing_path "$input_path")"

	case "$source_path" in
		"$HOME"/*) ;;
		*)
			echo "Refusing to track path outside \$HOME: $source_path" >&2
			return 1
			;;
	esac

	rel_path="${source_path#$HOME/}"
	tracked_path="$HOME_ROOT/$rel_path"

	if [[ "$source_path" == "$tracked_path" ]]; then
		echo "Path is already inside the tracked home tree: $source_path" >&2
		return 1
	fi

	mkdir -p "$(dirname "$tracked_path")"
	cp -f "$source_path" "$tracked_path"

	source_hash="$(hash_file "$source_path")"
	tracked_hash="$(hash_file "$tracked_path")"

	if [[ "$source_hash" != "$tracked_hash" ]]; then
		echo "Hash mismatch after copy; refusing to replace source." >&2
		echo "source  $source_hash" >&2
		echo "tracked $tracked_hash" >&2
		return 1
	fi

	echo "Track file:" >&2
	echo "  source  $source_path" >&2
	echo "  tracked $tracked_path" >&2
	echo "Hashes match:" >&2
	echo "  $source_hash" >&2

	if ! confirm_explicit "Replace $source_path with symlink to tracked copy?"; then
		echo "Cancelled." >&2
		return 1
	fi

	if [[ -L "$source_path" || -e "$source_path" ]]; then
		rm -f "$source_path"
	fi
	ln -s "$tracked_path" "$source_path"

	if [[ ! -L "$source_path" ]]; then
		echo "Failed to create symlink at $source_path" >&2
		return 1
	fi

	repo_hash="$(hash_file "$tracked_path")"
	if [[ "$repo_hash" != "$source_hash" ]]; then
		echo "Tracked file changed unexpectedly after linking." >&2
		return 1
	fi

	printf 'TRACKED %s -> %s\n' "$source_path" "$tracked_path"

	if command -v git-go >/dev/null 2>&1; then
		if confirm_explicit "Run git-go in $REPO_ROOT now?"; then
			(
				cd "$REPO_ROOT"
				exec git-go
			)
		fi
	fi
}

target_path_for() {
	local source_path="$1"
	local rel_path="${source_path#$HOME_ROOT/}"
	local target_rel_path="$rel_path"

	if [[ "$rel_path" == .local/bin/* ]]; then
		local target_dir="${rel_path%/*}"
		local target_name="${rel_path##*/}"
		if [[ "$target_name" == *.* ]]; then
			target_name="${target_name%.*}"
		fi
		target_rel_path="$target_dir/$target_name"
	fi
	printf '%s\n' "$HOME/$target_rel_path"
}

confirm_link() {
	local target_path="$1"
	local source_path="$2"
	confirm "Link $target_path -> $source_path?"
}

list_links() {
	local scope="${1:-all}"
	local source_path rel_path target_path

	while IFS= read -r source_path; do
		rel_path="${source_path#$REPO_ROOT/}"
		target_path="$(target_path_for "$source_path")"
		printf '%s -> %s\n' "$rel_path" "$target_path"
	done < <(iter_sources "$scope")
}

doctor_links() {
	local scope="${1:-all}"
	local source_path rel_path target_path current_target status

	while IFS= read -r source_path; do
		rel_path="${source_path#$REPO_ROOT/}"
		target_path="$(target_path_for "$source_path")"

		if [[ ! -e "$source_path" ]]; then
			status="missing-source"
		elif [[ -L "$target_path" ]]; then
			current_target="$(readlink "$target_path")"
			if [[ "$current_target" == "$source_path" ]]; then
				status="linked"
			elif [[ -e "$target_path" ]]; then
				status="wrong-link"
			else
				status="broken-link"
			fi
		elif [[ -e "$target_path" ]]; then
			status="plain-file"
		else
			status="missing-target"
		fi

		printf '%-14s %s -> %s\n' "$status" "$rel_path" "$target_path"
	done < <(iter_sources "$scope")
}

backup_target() {
	local target_path="$1"
	local backup_path="$BACKUP_ROOT/$(timestamp)$target_path"

	mkdir -p "$(dirname "$backup_path")"
	mv "$target_path" "$backup_path"
	printf 'Backed up %s to %s\n' "$target_path" "$backup_path"
}

apply_links() {
	local scope="${1:-all}"
	local source_path target_path current_target

	while IFS= read -r source_path; do
		target_path="$(target_path_for "$source_path")"

		if [[ ! -e "$source_path" ]]; then
			echo "Missing source: $source_path" >&2
			exit 1
		fi

		mkdir -p "$(dirname "$target_path")"

		if [[ -L "$target_path" ]]; then
			current_target="$(readlink "$target_path")"
			if [[ "$current_target" == "$source_path" ]]; then
				printf 'OK      %s\n' "$target_path"
				continue
			fi
		fi

		if ! confirm_link "$target_path" "$source_path"; then
			printf 'SKIPPED %s\n' "$target_path"
			continue
		fi

		if [[ -L "$target_path" ]]; then
			rm "$target_path"
		elif [[ -e "$target_path" ]]; then
			if cmp -s "$source_path" "$target_path"; then
				rm "$target_path"
			else
				backup_target "$target_path"
			fi
		fi

		ln -s "$source_path" "$target_path"
		printf 'LINKED  %s -> %s\n' "$target_path" "$source_path"
	done < <(iter_sources "$scope")
}

bootstrap() {
	local run_link=0

	while (($#)); do
		case "$1" in
			--link)
				run_link=1
				;;
			-h|--help)
				printf 'Usage: maurice bootstrap [--link]\n'
				return 0
				;;
			*)
				echo "Unknown bootstrap argument: $1" >&2
				return 1
				;;
		esac
		shift
	done

	mkdir -p "$(dirname "$INSTALL_DIR")"

	if [[ -d "$INSTALL_DIR/.git" ]]; then
		echo "Updating existing checkout at $INSTALL_DIR"
		git -C "$INSTALL_DIR" pull --ff-only
	elif [[ -e "$INSTALL_DIR" ]]; then
		echo "$INSTALL_DIR exists but is not a git checkout" >&2
		return 1
	else
		echo "Cloning $REPO_URL into $INSTALL_DIR"
		git clone "$REPO_URL" "$INSTALL_DIR"
	fi

	echo "Linking managed bin scripts into $HOME/.local/bin"
	"$INSTALL_DIR/home/.local/bin/maurice.sh" bins apply

	if [[ $run_link -eq 1 ]]; then
		"$INSTALL_DIR/home/.local/bin/maurice.sh" links apply
	else
		echo
		echo "Installed into $INSTALL_DIR"
		echo "Managed bins are now linked in:"
		echo "  $HOME/.local/bin"
		echo "Inspect link state with:"
		echo "  $INSTALL_DIR/home/.local/bin/maurice.sh links doctor"
		echo "Apply or repair links with:"
		echo "  $INSTALL_DIR/home/.local/bin/maurice.sh links apply"
	fi
}

main() {
	if (($# == 0)); then
		usage >&2
		exit 1
	fi

	case "${1:-}" in
		doctor)
			shift
			run_doctor "${1:-all}"
			;;
		investigate)
			case "${2:-bins}" in
				bins) investigate_bins ;;
				*) usage >&2; exit 1 ;;
			esac
			;;
		bootstrap)
			shift
			bootstrap "$@"
			;;
		add)
			shift
			add_tracked_file "$@"
			;;
		links)
			case "${2:-}" in
				list) list_links all ;;
				apply) apply_links all ;;
				*) usage >&2; exit 1 ;;
			esac
			;;
		bins)
			case "${2:-}" in
				list) list_links bins ;;
				apply) apply_links bins ;;
				*) usage >&2; exit 1 ;;
			esac
			;;
		*)
			usage >&2
			exit 1
			;;
	esac
}

main "$@"
