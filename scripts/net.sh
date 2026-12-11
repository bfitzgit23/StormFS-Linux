#!/bin/sh
# net.sh - network helpers for the three build trees.  Sourced, never run.
#
# The downloads of a full build run for hours, often over Wi-Fi.  A link that
# drops for ten seconds then must not end the build.  These helpers make a
# dropped link a pause:
#
#   net_prepare              turns Wi-Fi power saving off, once per run
#   net_wait <sec> [url]     waits until the link answers again
#   net_recover              reloads the driver and unblocks the radio
#   net_download u dest [n]  wget with resume, retries and recovery
#
# Every function uses its own variable names (_net_i, _net_w, _net_p, _net_u,
# _net_d, ...): a shared one was clobbered by net_recover() in the middle of
# net_download().
#   net_summary              prints the card, its driver and the interface
#   net_card / net_driver    the Broadcom DW1560 (14e4:43b1) only
#
# Why power saving: wl and brcmfmac both stall under load when the card enters
# power save.  `iw dev wlan0 set power_save off` (or `iwconfig wlan0 power
# off`) is the usual cure, and it lasts until the next boot.
#
# Why the DW1560 is special: 14e4:43b1 is a BCM4352.  brcmsmac, brcmfmac and
# b43 do not list it, so only the proprietary wl driver (broadcom-wl in this
# tree) can drive it.  With no wl module there is no wlan interface at all.
#
# POSIX sh: no "local", no arrays, because the callers run under dash too.

_net_have() { command -v "$1" >/dev/null 2>&1; }
_net_root() { [ "$(id -u 2>/dev/null)" = 0 ]; }

# The interface that carries the default route, else the first wireless one,
# else the first interface that is not lo.
net_iface() {
	_net_i=""
	if [ -r /proc/net/route ]; then
		_net_i=$(awk '$2 == "00000000" { print $1; exit }' /proc/net/route 2>/dev/null)
	fi
	if [ -z "$_net_i" ] && _net_have iw; then
		_net_i=$(iw dev 2>/dev/null | awk '/Interface/ { print $2; exit }')
	fi
	if [ -z "$_net_i" ] && [ -d /sys/class/net ]; then
		for _net_n in /sys/class/net/*; do
			[ "${_net_n##*/}" = lo ] && continue
			_net_i=${_net_n##*/}
			break
		done
	fi
	printf '%s\n' "$_net_i"
}

# Every wireless interface, one per line.
net_wireless() {
	for _net_w in /sys/class/net/*; do
		[ -d "$_net_w/wireless" ] || continue
		printf '%s\n' "${_net_w##*/}"
	done
}

# The DW1560 line from lspci, if this machine has the card.
net_card() {
	_net_have lspci || return 1
	lspci -nn 2>/dev/null | grep -i '14e4:43b1'
}

# The kernel driver in use for that card, if any.
net_driver() {
	_net_have lspci || return 1
	lspci -nnk 2>/dev/null | awk '
		/14e4:43b1/ { f = 1; next }
		f && /^[^ \t]/ { exit }
		f && /Kernel driver in use/ { print $NF; exit }'
}

# Turn power saving off on every wireless interface.
net_power_save_off() {
	_net_off=0
	for _net_p in $(net_wireless); do
		if _net_have iw; then
			iw dev "$_net_p" set power_save off 2>/dev/null && _net_off=$((_net_off + 1))
		elif _net_have iwconfig; then
			iwconfig "$_net_p" power off 2>/dev/null && _net_off=$((_net_off + 1))
		fi
	done
	[ "$_net_off" -gt 0 ]
}

# Run once before the first download.
net_prepare() {
	[ "${_NET_READY:-0}" = 1 ] && return 0
	_NET_READY=1
	net_power_save_off >/dev/null 2>&1 &&
		printf 'net: Wi-Fi power saving is off\n'
	# A soft block after a resume leaves the card silent with no other sign.
	if _net_root && _net_have rfkill; then
		rfkill unblock wifi 2>/dev/null
	fi
	return 0
}

# Reload the driver when the interface is gone, then turn power saving off.
net_recover() {
	_net_i=$(net_iface)
	if [ -z "$_net_i" ] && _net_root; then
		if net_card >/dev/null 2>&1; then
			modprobe wl 2>/dev/null || modprobe brcmfmac 2>/dev/null || true
			sleep 3
		fi
	fi
	if _net_root && _net_have rfkill; then
		rfkill unblock wifi 2>/dev/null
	fi
	net_power_save_off >/dev/null 2>&1
	[ -n "$(net_iface)" ]
}

# Wait until <url> answers, at most <seconds> (default 60).
net_wait() { # net_wait <seconds> [url]
	_net_secs=${1:-60}
	_net_url=${2:-https://cdn.kernel.org/}
	_net_used=0
	while [ "$_net_used" -lt "$_net_secs" ]; do
		if _net_have wget; then
			wget -q --spider --timeout=10 --tries=1 "$_net_url" 2>/dev/null &&
				return 0
		elif _net_have curl; then
			curl -fsSL --max-time 10 -r 0-0 -o /dev/null "$_net_url" 2>/dev/null &&
				return 0
		elif ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1; then
			return 0
		fi
		sleep 5
		_net_used=$((_net_used + 5))
	done
	return 1
}

# net_download <url> <dest> [tries]
#
# wget does the download, as the LFS book does it: --continue resumes, --tries
# and --waitretry retry, and --read-timeout=60 makes a link that sends nothing
# for a minute a failure, so this loop retries instead of hanging until the
# build looks frozen.  curl is the fallback for a host without wget.
#
# Each attempt also runs under `timeout` for NET_ATTEMPT_LIMIT seconds
# (default 600).  A mirror that accepts the connection and then stalls in the
# TLS handshake never reaches --read-timeout, and that hang looks like a
# frozen build.  --continue keeps the bytes of a killed attempt.
net_download() {
	_net_u=$1
	_net_d=$2
	_net_tries=${3:-10}
	[ -s "$_net_d" ] && return 0
	mkdir -p "$(dirname "$_net_d")" || return 1
	net_prepare
	_net_try=0
	while [ "$_net_try" -lt "$_net_tries" ]; do
		_net_try=$((_net_try + 1))
		# A server that ignores Range answers 416 to a resume, so drop the
		# partial file after the second failure and start again.
		[ "$_net_try" -ge 3 ] && rm -f "$_net_d.part"
		if _net_have wget; then
			set -- wget --continue --tries=3 --waitretry=5 \
				--connect-timeout=30 --dns-timeout=10 --read-timeout=60 \
				--output-document="$_net_d.part" "$_net_u"
			# A mirror that accepts the connection and then sends nothing does
			# not always trip --read-timeout: wget waits inside the TLS
			# handshake.  So a whole attempt gets a wall clock, and the next
			# one resumes from the partial file.
			if _net_have timeout; then
				set -- timeout "${NET_ATTEMPT_LIMIT:-600}" "$@"
			fi
			if "$@"; then
				mv "$_net_d.part" "$_net_d"
				return 0
			fi
		elif _net_have curl; then
			set -- curl -fL --retry 3 --retry-delay 5 --connect-timeout 30 \
				--speed-limit 1024 --speed-time 60 \
				--continue-at - -o "$_net_d.part" "$_net_u"
			if _net_have timeout; then
				set -- timeout "${NET_ATTEMPT_LIMIT:-600}" "$@"
			fi
			if "$@"; then
				mv "$_net_d.part" "$_net_d"
				return 0
			fi
		else
			printf 'net: need wget or curl to download %s\n' "$_net_u" >&2
			return 1
		fi
		printf 'net: %s failed (try %s of %s); waiting for the link\n' \
			"$(basename "$_net_d")" "$_net_try" "$_net_tries" >&2
		net_recover >/dev/null 2>&1
		net_wait 60 >/dev/null 2>&1
	done
	printf 'net: gave up on %s after %s attempt(s)\n' "$_net_u" "$_net_tries" >&2
	return 1
}

# What the downloads depend on, in one block.  Never fails the caller.
net_summary() {
	printf 'network\n'
	if net_card >/dev/null 2>&1; then
		_net_drv=$(net_driver 2>/dev/null)
		[ -n "$_net_drv" ] || _net_drv=none
		printf '  card:    Broadcom BCM4352 (Dell DW1560, 14e4:43b1)\n'
		printf '  driver:  %s\n' "$_net_drv"
		case $_net_drv in
			wl) ;;
			none|brcmfmac|brcmsmac|b43)
				printf '  note:    this card needs wl (the broadcom-wl package);\n'
				printf '           brcmfmac has no support for 14e4:43b1\n'
				;;
		esac
	fi
	_net_i=$(net_iface)
	if [ -n "$_net_i" ]; then
		printf '  iface:   %s (%s)\n' "$_net_i" \
			"$(cat "/sys/class/net/$_net_i/operstate" 2>/dev/null || echo unknown)"
		if _net_have iw; then
			_net_ps=$(iw dev "$_net_i" get power_save 2>/dev/null | sed 's/.*: //')
			printf '  power:   %s\n' "${_net_ps:-unknown}"
		fi
	else
		printf '  iface:   none\n'
	fi
	if net_wait 10 >/dev/null 2>&1; then
		printf '  link:    ok\n'
	else
		printf '  link:    down (curl https://cdn.kernel.org/ fails)\n'
	fi
	return 0
}
