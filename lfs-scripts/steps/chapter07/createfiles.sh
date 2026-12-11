#!/bin/sh
# Generated from the LFS book: chapter07/createfiles.xml
#
# This step runs on the host, before the chroot exists, so every path carries
# $LFS.  Without the prefix it would overwrite the host's /etc/passwd.
#
# The book's last line is `exec /usr/bin/bash --login`, which is the command
# that enters the chroot and not a step: it ended the script, so the /var/log
# files below never ran.  It is gone.
set -e

LFS=${LFS:-/mnt/lfs}
[ -d "$LFS/etc" ] || { echo "createfiles: no $LFS/etc; run stage 2 after layout.sh" >&2; exit 1; }

# -f: /etc/mtab may already be a link, and a plain ln then stops with
# "File exists" (the host's own /etc/mtab is the case that used to stop here).
ln -sfv /proc/self/mounts "$LFS/etc/mtab"
cat > "$LFS/etc/hosts" << EOF
127.0.0.1  localhost $(hostname)
::1        localhost
EOF
cat > "$LFS/etc/passwd" << "EOF"
root:x:0:0:root:/root:/bin/bash
bin:x:1:1:bin:/dev/null:/usr/bin/false
daemon:x:6:6:Daemon User:/dev/null:/usr/bin/false
messagebus:x:18:18:D-Bus Message Daemon User:/run/dbus:/usr/bin/false
uuidd:x:80:80:UUID Generation Daemon User:/dev/null:/usr/bin/false
pacman:x:102:102:Pacman Packaging User:/home/pacman:/bin/bash
nobody:x:65534:65534:Unprivileged User:/dev/null:/usr/bin/false
EOF
cat > "$LFS/etc/group" << "EOF"
root:x:0:
bin:x:1:daemon
sys:x:2:
kmem:x:3:
tape:x:4:
tty:x:5:
daemon:x:6:
floppy:x:7:
disk:x:8:
lp:x:9:
dialout:x:10:
audio:x:11:
video:x:12:
utmp:x:13:
cdrom:x:15:
adm:x:16:
messagebus:x:18:
input:x:24:
mail:x:34:
kvm:x:61:
uuidd:x:80:
wheel:x:97:
pacman:x:102:
users:x:999:
nogroup:x:65534:
EOF

# The book appends the tester user for the test suites.  The write above
# replaces the file, so this is a check, not an append: a second run must not
# add a second tester line.
grep -q '^tester:' "$LFS/etc/passwd" ||
	echo "tester:x:101:101::/home/tester:/bin/bash" >> "$LFS/etc/passwd"
grep -q '^tester:' "$LFS/etc/group" ||
	echo "tester:x:101:" >> "$LFS/etc/group"
mkdir -pv "$LFS/home/tester"
# The number is the target's gid for tester, which the host may not have.
chown -v 101:101 "$LFS/home/tester"

# The host's locale data is not the target's, so the prefix makes localedef
# read the host sources and write under $LFS.  It is not needed to continue:
# a failure only warns.
if ! localedef -i C -f UTF-8 --prefix="$LFS" C.UTF-8; then
	echo "createfiles: localedef could not write C.UTF-8; run 'localedef -i C -f UTF-8 C.UTF-8' in the chroot later" >&2
fi

touch "$LFS"/var/log/{btmp,lastlog,faillog,wtmp}
# 13 is the target's utmp gid (see /etc/group above).
chgrp -v 13 "$LFS/var/log/lastlog"
chmod -v 664  "$LFS/var/log/lastlog"
chmod -v 600  "$LFS/var/log/btmp"
