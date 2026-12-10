#!/bin/sh
# tui.sh - dialog / whiptail menus with a plain-text fallback.
# Every function works when no TUI tool is installed, so the scripts run on a
# bare host, over ssh, or from a CI job.  Set TUI=plain|dialog|whiptail to force.

TUI=${TUI:-auto}
TITLE="BLFS (pacman + SysVinit) builder"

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

# tui_msg <text>
tui_msg() {
	case $(tui_tool) in
		dialog)   dialog --title "$TITLE" --msgbox "$*" 16 72 ;;
		whiptail) whiptail --title "$TITLE" --msgbox "$*" 16 72 ;;
		*)        printf '\n%s\n\n' "$*" >&2; printf 'press enter: ' >&2; read -r _ || true ;;
	esac
}

# tui_yesno <text> -> 0 = yes
tui_yesno() {
	case $(tui_tool) in
		dialog)   dialog --title "$TITLE" --yesno "$*" 12 72 ;;
		whiptail) whiptail --title "$TITLE" --yesno "$*" 12 72 ;;
		*)        printf '%s [y/N] ' "$*"; read -r a || a=n
		          case $a in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac ;;
	esac
}

# tui_input <prompt> [default] -> prints the answer
# Prompts go to stderr: the answer is captured with $(...), the prompt is not.
tui_input() {
	p=$1; d=${2:-}
	case $(tui_tool) in
		dialog)   dialog --title "$TITLE" --inputbox "$p" 10 72 "$d" 3>&1 1>&2 2>&3 ;;
		whiptail) whiptail --title "$TITLE" --inputbox "$p" 10 72 "$d" 3>&1 1>&2 2>&3 ;;
		*)        printf '%s [%s]: ' "$p" "$d" >&2; read -r a || a=
		          printf '%s\n' "${a:-$d}" ;;
	esac
}

# tui_menu <prompt> <tag> <label> <tag> <label> ... -> prints the chosen tag
tui_menu() {
	prompt=$1; shift
	case $(tui_tool) in
		dialog)   dialog --title "$TITLE" --menu "$prompt" 24 76 15 "$@" 3>&1 1>&2 2>&3 ;;
		whiptail) whiptail --title "$TITLE" --menu "$prompt" 24 76 15 "$@" 3>&1 1>&2 2>&3 ;;
		*)
			tags=""
			i=1
			while [ $# -ge 2 ]; do
				printf '  %2d) %-24s %s\n' "$i" "$1" "$2" >&2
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

# tui_checklist <prompt> <tag> <label> <on|off> ... -> chosen tags, one per line
tui_checklist() {
	prompt=$1; shift
	case $(tui_tool) in
		dialog|whiptail)
			$(tui_tool) --title "$TITLE" --checklist "$prompt" 24 78 15 "$@" \
				3>&1 1>&2 2>&3 | tr -d '"' | tr ' ' '\n'
			;;
		*)
			tags=""
			def=""
			i=1
			while [ $# -ge 3 ]; do
				printf '  %2d) [%s] %-26s %s\n' "$i" "$3" "$1" "$2" >&2
				tags="$tags $1"
				case $3 in on|ON) def="$def $i" ;; esac
				i=$((i + 1)); shift 3
			done
			printf '%s\nnumbers to ENABLE (space separated, empty = %s): ' \
				"$prompt" "${def:-none}" >&2
			read -r n || n=
			[ -n "$n" ] || n="$def"
			for k in $n; do
				j=1
				for t in $tags; do
					[ "$j" = "$k" ] && echo "$t"
					j=$((j + 1))
				done
			done
			;;
	esac
}
