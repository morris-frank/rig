#!/usr/bin/env bash

set -euo pipefail

REPO_URL="${MAURICE_REPO_URL:-https://github.com/morris-frank/.config.git}"
INSTALL_DIR="${MAURICE_HOME:-$HOME/.config/maurice}"

usage() {
	cat <<'EOF'
Usage: install.sh [--link]

Installs or updates the maurice dotfiles repo into $HOME/.config/maurice.
Pass --link to immediately apply managed symlinks after install.
EOF
}

run_link=0

while (($#)); do
	case "$1" in
		--link)
			run_link=1
			;;
		-h | --help)
			usage
			exit 0
			;;
		*)
			echo "Unknown argument: $1" >&2
			usage >&2
			exit 1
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
	exit 1
else
	echo "Cloning $REPO_URL into $INSTALL_DIR"
	git clone "$REPO_URL" "$INSTALL_DIR"
fi

echo "Linking managed bin scripts into $HOME/.local/bin"
"$INSTALL_DIR/bin/maurice" bins apply

if [[ $run_link -eq 1 ]]; then
	"$INSTALL_DIR/bin/maurice" links apply
else
	echo
	echo "Installed into $INSTALL_DIR"
	echo "Managed bins are now linked in:"
	echo "  $HOME/.local/bin"
	echo "Inspect link state with:"
	echo "  $INSTALL_DIR/bin/maurice links doctor"
	echo "Apply or repair links with:"
	echo "  $INSTALL_DIR/bin/maurice links apply"
fi
