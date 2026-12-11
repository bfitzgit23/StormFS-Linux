#!/bin/sh
# tui.sh - dialog / whiptail menus with a plain-text fallback.
#
# The same helper apt-scripts and blfs-scripts use, so the three drivers look
# and behave the same.  Every function works when no TUI tool is installed;
# TUI=plain|dialog|whiptail forces one.

TUI=${TUI:-auto}
TITLE="StormFS LFS builder"

have() { command -v "$1" >/dev/null 2>&1; }

tui_tool() {
	case $TUI in
		dialog)   have dialog && { echo dialog; return; } ;;
		whiptail) have whiptail && { echo whiptail; return; } ;;
		plain)    echo plain; return ;;
	esac
	if have dialog; then echo dialog
	elif have whiptail; then echo whiptail
	else echo plain
	fi
}

tui_msg() {
	case $(tui_tool) in
		dialog)   dialog --title "$TITLE" --msgbox "$*" 18 74 ;;
		whiptail) whiptail --title "$TITLE" --msgbox "$*" 18 74 ;;
		*)        printf '\n%s\n\n' "$*" >&2; printf 'press enter: ' >&2; read -r _ || true ;;
	esac
}

tui_yesno() {
	case $(tui_tool) in
		dialog)   dialog --title "$TITLE" --yesno "$*" 12 74 ;;
		whiptail) whiptail --title "$TITLE" --yesno "$*" 12 74 ;;
		*)        printf '%s [y/N] ' "$*"; read -r a || a=n
		          case $a in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac ;;
	esac
}

tui_input() {
	p=$1; d=${2:-}
	case $(tui_tool) in
		dialog)   dialog --title "$TITLE" --inputbox "$p" 10 74 "$d" 3>&1 1>&2 2>&3 ;;
		whiptail) whiptail --title "$TITLE" --inputbox "$p" 10 74 "$d" 3>&1 1>&2 2>&3 ;;
		*)        printf '%s [%s]: ' "$p" "$d" >&2; read -r a || a=
		          printf '%s\n' "${a:-$d}" ;;
	esac
}

# tui_menu <prompt> <tag> <label> ... -> chosen tag on stdout
tui_menu() {
	prompt=$1; shift
	case $(tui_tool) in
		dialog)   dialog --title "$TITLE" --menu "$prompt" 24 76 16 "$@" 3>&1 1>&2 2>&3 ;;
		whiptail) whiptail --title "$TITLE" --menu "$prompt" 24 76 16 "$@" 3>&1 1>&2 2>&3 ;;
		*)
			printf '\n%s\n' "$prompt" >&2
			tags=""
			i=1
			while [ $# -ge 2 ]; do
				printf '  %2d) %-14s %s\n' "$i" "$1" "$2" >&2
				tags="$tags $1"
				i=$((i + 1)); shift 2
			done
			printf 'number (empty = quit): ' >&2
			read -r n || n=
			[ -n "$n" ] || return 1
			j=1
			for t in $tags; do
				[ "$j" = "$n" ] && { echo "$t"; return 0; }
				j=$((j + 1))
			done
			return 1
			;;
	esac
}
