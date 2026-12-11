#!/bin/sh
#
# lfs.sh - one menu for lfs-scripts.
#
# The stages themselves live in bootstrap.sh; this driver only asks which one
# to run and shows what is already done.  It needs dialog or whiptail for the
# full screen menu.  Without either, it prints a numbered list and reads a
# number, so it works over a plain ssh session.
#
#   ./lfs.sh                 menu
#   ./lfs.sh status          what is done
#   ./lfs.sh <stage> [args]  pass straight through to bootstrap.sh
#
# Environment: LFS (target root, /mnt/lfs), KERNEL (7.4-rc6), TUI (auto|plain).

HERE=$(cd "$(dirname "$0")" && pwd)
LFS=${LFS:-/mnt/lfs}
KERNEL=${KERNEL:-7.4-rc6}
export LFS KERNEL
export LFS_SCRIPTS_DIR="$HERE"

. "$HERE/lib/common.sh"
. "$HERE/lib/tui.sh"

run() {
	printf '==> bootstrap.sh %s\n' "$*"
	sh "$HERE/bootstrap.sh" "$@"
}

# ---------------------------------------------------------------- status ----
status_text() {
	_m="not mounted"
	if command -v mountpoint >/dev/null 2>&1; then
		mountpoint -q "$LFS" && _m="mounted"
	elif [ -r /proc/mounts ] && grep -q " $LFS " /proc/mounts; then
		_m="mounted"
	fi
	_layout=no;  [ -d "$LFS/usr/bin" ] && _layout=yes
	_tool=no;    [ -x "$LFS/tools/bin/gcc" ] && _tool=yes
	_base=no;    [ -x "$LFS/usr/bin/pacman" ] && _base=yes
	_src=$(ls "$LFS/sources" 2>/dev/null | wc -l)
	_lfsuser=no
	id -u lfs >/dev/null 2>&1 && _lfsuser=yes
	_kern="none"
	_k=$(ls "$LFS"/boot/vmlinuz-* 2>/dev/null | head -n 1)
	[ -n "$_k" ] && _kern=$(basename "$_k")
	_grub=no
	[ -f "$LFS/boot/grub/grub.cfg" ] && _grub=yes
	_init=no
	[ -f "$LFS/etc/inittab" ] && _init=yes

	printf 'target: %s\n' "$LFS"
	printf 'kernel: %s\n\n' "$KERNEL"
	printf 'disk:       %s\n' "$_m"
	printf 'layout:     %s\n' "$_layout"
	printf 'sources:    %s files in %s/sources\n' "$_src" "$LFS"
	printf 'lfs user:   %s\n' "$_lfsuser"
	printf 'toolchain:  %s\n' "$_tool"
	printf 'base:       %s\n' "$_base"
	printf 'kernel:     %s\n' "$_kern"
	printf 'inittab:    %s\n' "$_init"
	printf 'bootloader: %s (grub.cfg)\n' "$_grub"
}

show_status() { tui_msg "$(status_text)"; }

# ----------------------------------------------------------- bootloader -----
# The boot stage has options, so it gets a second menu: detect the firmware
# type, look at the plan first, or force EFI/BIOS.
boot_menu() {
	while :; do
		choice=$(tui_menu "Bootloader: /etc/fstab and GRUB" \
			auto "detect EFI or BIOS, then install" \
			dry  "print the plan, write nothing" \
			efi  "force the x86_64-efi install" \
			bios "force i386-pc, then ask for the disk" \
			back "return to the main menu") || return 0
		case $choice in
			auto) run boot ;;
			dry)  run boot --dry-run ;;
			efi)  run boot --efi ;;
			bios)
				dev=$(tui_input "Disk for the i386-pc boot code" "/dev/sda")
				[ -n "$dev" ] && run boot --bios --disk "$dev"
				;;
			back|*) return 0 ;;
		esac
		printf '\n'
	done
}

# ------------------------------------------------------------------ menu ----
menu() {
	while :; do
		choice=$(tui_menu "LFS build menu - target $LFS" \
			status    "what is done" \
			host      "check the host tools" \
			hostget   "install missing host tools" \
			disk      "partition and mount a disk (root)" \
			umount    "unmount the target" \
			layout    "create the FHS layout (root)" \
			net       "check the network" \
			sources   "download and verify the sources" \
			user      "create the lfs user (root)" \
			install   "automated install, or from an archive (root)" \
			chap9     "finish chapter 9: bootscripts and files (root)" \
			stage1    "build the temporary toolchain" \
			stage2    "build the base system (root)" \
			stage3    "rebuild the base system (root)" \
			stage4    "compress the base system" \
			kernel    "build the kernel (root)" \
			config    "write /etc/inittab, hosts, shells (root)" \
			restore   "unpack lfs-rootfs.tar.xz into the target (root)" \
			boot      "write fstab and install GRUB (root)" \
			iso       "build the installer ISO (root)" \
			env       "change LFS and KERNEL" \
			quit      "leave") || return 0
		case $choice in
			status)  show_status ;;
			host)    . "$HERE/deps.sh"; deps_report; deps_check ;;
			hostget) . "$HERE/deps.sh"; deps_report; deps_check --install ;;
			disk)
				dev=$(tui_input "Block device to erase and use" "/dev/sdb")
				[ -n "$dev" ] || continue
				if tui_yesno "This ERASES $dev and mounts it at $LFS. Continue?"; then
					run disk "$dev" --yes
				fi
				;;
			umount)  run umount ;;
			layout)  run layout ;;
			net)     run net ;;
			sources) run sources ;;
			user)    run user ;;
			install)
				a=$(tui_input "Archive to restore first (empty = build from sources)" "")
				if [ -n "$a" ]; then
					tui_yesno "Restore $a, finish chapter 9, the kernel if it is missing, then ask about GRUB?" &&
						run install --archive "$a"
				elif tui_yesno "Run layout, user, sources, toolchain, base system and kernel in one go? This takes hours."; then
					run install
				fi
				;;
			chap9)
				tui_yesno "Install udev and the bootscripts, then write /etc/inittab and the other system files?" &&
					run 9
				;;
			stage1)  run 1 ;;
			stage2)  run 2 ;;
			stage3)  run 3 ;;
			stage4)
				out=$(tui_input "Output file" "$PWD/lfs-rootfs.tar.xz")
				run 4 "$out"
				;;
			kernel)  run kernel ;;
			config)  run config ;;
			restore)
				f=$(tui_input "Archive to unpack into $LFS" "$PWD/lfs-rootfs.tar.xz")
				if [ -n "$f" ]; then
					if tui_yesno "Remove the leftovers of an aborted build first (tools/, usr/, an empty boot/)? sources/ and a boot/ with a kernel stay."; then
						run restore "$f" --clean
					elif tui_yesno "Unpack over what is there instead? Nothing is removed."; then
						run restore "$f" --force
					fi
				fi
				;;
			boot)    boot_menu ;;

			iso)
				out=$(tui_input "ISO path (empty for the default)" "")
				run iso "$out"
				;;
			env)
				v=$(tui_input "Target root (LFS)" "$LFS")
				[ -n "$v" ] && LFS=$v
				v=$(tui_input "Kernel version" "$KERNEL")
				[ -n "$v" ] && KERNEL=$v
				export LFS KERNEL
				;;
			quit)    return 0 ;;
			*)       ;;
		esac
		printf '\n'
	done
}

case ${1:-} in
	'')       menu ;;
	status)   status_text ;;
	help|-h|--help)
		sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
		;;
	*)        run "$@" ;;
esac
exit 0
