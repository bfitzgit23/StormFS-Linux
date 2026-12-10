# YouTube notes: building StormFS from source (LFS + pacman + SysVinit)

A video plan for one 18-20 minute video, plus the shorts you can cut from it.

Target audience: people who installed Ubuntu once, and people who have built LFS
before and want the pacman version. Both must stay awake.

> Honesty note for the edit: this build has **not** been run end to end. Do not
> say "I tested this" on camera. Say "here is the plan, here is where it usually
> breaks" and show the real run when you record it. The times below are
> estimates for the hardware named, not measurements.

---

## The running gag: the paper chain

You need one prop and it costs almost nothing.

**Prop:** a stack of paper strips, a glue stick, and a marker.

**Rule:** every finished package adds one paper link to a chain that hangs
across the desk. A failed package gets a link with a red X, and that link is cut
out of the chain with scissors on camera.

Why it works:

* it turns a wall of compiler text into a visual progress bar;
* viewers see the chain grow even when nothing on screen changes for minutes;
* the scissors moment is a natural cut point and a natural joke;
* by the end, the chain's length is the payoff shot - it hangs off the desk.

Cut to the chain at every chapter change. Same camera angle, same lamp, so the
growth is obvious without a word of narration.

---

## Cold open (0:00 - 0:45)

No greeting. No "welcome back". Start mid-action.

**On screen:** a terminal scrolling fast, then a hard cut to a blank screen, then
the finished desktop with a browser open.

| On screen | Say this |
|---|---|
| Fast scrolling build log | "This computer has no operating system right now. It has a compiler and a network cable." |
| Cut to black | "In about four hours it will have a desktop, a browser, an office suite and an installer." |
| Cut to the paper chain, one link | "Every package adds one link to this chain. If a build fails, I cut the link out." |
| Cut to the finished XFCE desktop | "No Ubuntu. No Arch. Every program compiled here, on this desk, from source code." |
| Cut to the ISO file size on screen | "And at the end, one file you can boot on any PC with BIOS or UEFI." |
| Hard cut to title card | "This is StormFS. Let's break it." |

Do not explain the joke. Move on.

---

## Chapter list

| Time | Chapter | Job of the chapter |
|---|---|---|
| 0:45 | What we are building | set expectations in 60 seconds |
| 2:00 | For beginners: why hours | explain a source build without condescension |
| 4:00 | Host prep | show the dependency check working on more than one distro |
| 6:30 | The toolchain | the long quiet part - keep it visual |
| 9:00 | The base system | show pacman doing the work |
| 11:00 | Desktop and apps | the reward chapter: XFCE, Firefox, Wine, VirtualBox |
| 14:00 | Making the ISO | BIOS + UEFI, GRUB + syslinux |
| 16:00 | First boot | the payoff: the installer runs |
| 18:00 | Reality check | expectation vs reality, failures, CTA |

---

## 0:45 - What we are building

**On screen:** the finished desktop, then a split screen of the three books and
the repo.

| On screen | Say this |
|---|---|
| XFCE desktop, browser open | "A working desktop. Built here. Nothing downloaded prebuilt except two browsers." |
| Book page on screen | "The base follows Linux From Scratch, the pacman edition, with SysVinit." |
| Show `blfs.sh` menu | "On top of that, one script adds the desktop, the apps, and an installer." |
| Show the menu with arrow keys | "It has a menu, it has resume, and it works whether you have apt, dnf or pacman on the host." |

**The mistake here:** people think the ISO is the whole distro. It is not. The
ISO carries the system you built. Say that clearly once.

---

## 2:00 - For beginners: why this takes hours

This chapter keeps half the audience. Do not skip it, and do not talk down.

**On screen:** a simple diagram drawn on paper, filmed from above.

| On screen | Say this |
|---|---|
| Paper with "source code" and "program" | "A program ships two ways: as source code, or as a compiled file." |
| Draw an arrow | "Ubuntu gives you the compiled file. It was built for a generic computer." |
| Draw a second arrow, labelled "you" | "This script gives you the source. Your CPU compiles it." |
| Hold up a frozen meal, then vegetables | "One is a frozen dinner. The other is cooking. Both feed you. One takes longer." |
| Show `nproc` output | "Eight cores. That is your oven size." |

**The mistake here:** "just use Arch". Answer it once, calmly: Arch gives you
prebuilt packages too. This is about controlling what is on the disk.

**Retention beat:** end the chapter with a number. "Four hours. If that sounds
too long, the next chapter is for you."

---

## 4:00 - Host prep

**On screen:** a clean host, then `./blfs.sh host`.

| On screen | Say this |
|---|---|
| `./blfs.sh host` | "The script looks for the tools it needs. Compiler, mksquashfs, xorriso, dialog." |
| Output listing missing tools | "It says what is missing, in the names your package manager uses." |
| `./blfs.sh host --install` | "One flag installs them. apt, dnf, pacman, zypper, apk, xbps, emerge - all handled." |
| Show `blfs.sh` menu | "If you skip the flag, it prints the command and changes nothing." |
| Show free disk space | "You need about 40 GB free. Partitions, source, packages, ISO." |

**The mistake here:** running the build on a live USB. It is slow, it runs out
of space, and a reboot loses everything. Use a real install or a VM with a disk.

**Cut to the chain:** add the first three links. Say the total: "three down."

---

## 6:30 - The toolchain

The hardest part to film, because it is quiet. Make it visual.

| On screen | Say this |
|---|---|
| `./blfs.sh base 1` | "Stage one builds a temporary compiler. It is not the final one." |
| Slow pan over the log | "Binutils, gcc, glibc, again. The book calls this the toolchain." |
| Show one line: `==> gcc-pass1` | "This is the package most people fail on. Watch what happens." |
| Cut to chain, add links | "Each link is a package. We are at nine." |
| Speed up the log 8x | "Nothing to see for forty minutes. This is the build, not a tutorial." |

**The mistake here:** using the host's `gcc` for the whole build. The temporary
toolchain exists so the final system does not inherit the host's compiler
settings.

**Retention beat:** a timer in the corner of the frame for this chapter only.
People stay to watch the number climb.

---

## 9:00 - The base system

| On screen | Say this |
|---|---|
| `./blfs.sh base 2` | "Now the real packages. This is where pacman appears." |
| Show a PKGBUILD | "Every package is a recipe. Where to download, how to build, what to install." |
| Show `mkpkg` running | "The recipe builds as a normal user, then pacman installs the result." |
| Show `pacman -Q` output | "From now on, this is a real package-managed system." |
| Cut to chain, long now | "Sixty links. And yes, the chain is the point." |

**The mistake here:** running the build as root. Only the install steps need
root. Building as root hides permission bugs and can break the target.

**Cut point:** scissors. Cut one red link. Do not explain which package failed
yet. Save it for the reality check.

---

## 11:00 - Desktop and apps

The reward chapter. Show the finished things working.

| On screen | Say this |
|---|---|
| `./blfs.sh x11` | "Xorg, the GTK3 libraries, fonts. The ground the desktop stands on." |
| `./blfs.sh desktop` | "XFCE 4.20, the full goodies set, and LightDM as the login screen." |
| Show the panel plugins list | "Every panel plugin, every Thunar plugin. The whole set, not a sample." |
| Cut to XFCE desktop booting | "This is where it starts to look like a computer." |
| `./blfs.sh extras` | "Then the apps: Firefox and Chromium as binaries, LibreOffice, Wine, VirtualBox." |
| Show `wine --version` in a terminal | "Wine runs Windows programs. Winetricks fixes the rough edges." |
| Show VirtualBox window | "VirtualBox builds a kernel module against the kernel we built earlier." |
| Show Discord, RustDesk, GParted, Mintstick icons | "Chat, remote desktop, disk tools, USB writer." |

**The mistake here:** expecting the desktop to build before the graphics stack.
XFCE needs GTK3 and Xorg, so the `x11` group comes first. Run
`./blfs.sh check` to see the missing modules by name, then the `x11` group to
fill them.

---

## 14:00 - Making the ISO

| On screen | Say this |
|---|---|
| `./blfs.sh iso /tmp/stormfs.iso` | "One command packs the whole system into one file." |
| Show mksquashfs progress | "The root filesystem is compressed into one read-only image." |
| Show `isolinux.cfg` and `grub.cfg` | "Two bootloaders. syslinux for BIOS, GRUB for UEFI." |
| Show `xorriso` line with both | "One file that boots on either. Old laptop, new laptop." |
| Kill it halfway, run again | "Watch this. I stop it here." |
| Re-run, it skips finished steps | "Same command. It picks up where it stopped." |

**The mistake here:** burning the ISO before testing it in a VM. Test in QEMU
first. A bad ISO can still boot and then fail during install.

**Retention beat:** the interrupted build is the strongest moment in the video.
Do not cut it.

---

## 16:00 - First boot

| On screen | Say this |
|---|---|
| QEMU boot menu, BIOS | "BIOS first. syslinux menu." |
| QEMU boot menu, UEFI | "Same file, UEFI this time. GRUB menu." |
| Desktop appears | "Live desktop. XFCE, LightDM, no password." |
| Calamares installer opens | "The installer is Calamares, with a preset for this system." |
| Show partitioning screen | "It knows about pacman, LightDM and SysVinit, so it does not try to enable systemd." |
| Show install progress | "It unpacks the system, sets the bootloader, creates the user." |
| Reboot into installed system | "That is the install. From source code to a booting machine." |

**The mistake here:** installing over the disk that holds the build. Say it
plainly: use a VM or a spare disk.

---

## 18:00 - Reality check

**On screen:** the timer, the chain, and a table of what broke.

| On screen | Say this |
|---|---|
| Timer | "Four hours on this machine. Two on a fast desktop, eight on an old laptop." |
| Chain with cut links | "Three packages failed. Here is what they were." |
| Table: host deps, checksum, disk space | "The same three things break for almost everyone." |

**Expectation vs reality - say it like this:**

| Expectation | Reality |
|---|---|
| "It just works" | The first run fails. The second run finishes. Resume is the feature. |
| "It is fast" | The toolchain takes the longest. Nothing speeds that up. |
| "I need to watch it" | No. Leave it. Come back. The state file remembers. |
| "Everything is included" | Xorg and GTK3 come from the BLFS book. That is a separate build. |
| "One ISO fits all" | BIOS and UEFI, yes. 32-bit CPUs, no. |

**The three usual failures:**

1. **Host deps.** `mksquashfs` or `xorriso` missing. Fix: `./blfs.sh host --install`.
2. **Checksum.** Upstream replaced a tarball. Fix: update the hash in the
   manifest, run `./blfs.sh ports`.
3. **Disk space.** The build stops near the end, which feels like a package
   bug. Fix: 40 GB free, then resume.

---

## Do not do this

* Do not build on a live USB.
* Do not run `makepkg` as root.
* Do not delete `state/build.state` to fix a failure. Fix the package.
* Do not install the host's `gtk3` into the target.
* Do not skip `./blfs.sh check` before the desktop.
* Do not say "it works" before the first boot finishes.
* Do not promise 32-bit Windows programs if you built Wine 64-bit only.
* Do not reboot during the toolchain stage.

---

## Retention map

A beat every 60-90 seconds. Nothing here is filler.

| Time | Beat |
|---|---|
| 0:00 | cold open, terminal + black screen |
| 0:45 | chain introduced |
| 1:30 | menu on screen, arrow keys |
| 2:30 | paper diagram, frozen meal |
| 3:30 | `nproc`, "that is your oven size" |
| 4:30 | dependency check on a second distro |
| 5:30 | disk space warning |
| 6:30 | toolchain starts, timer appears |
| 7:30 | gcc line, "this is where people fail" |
| 8:30 | scissors tease |
| 9:30 | first PKGBUILD on screen |
| 10:30 | `pacman -Q` proof |
| 11:30 | XFCE boots |
| 12:30 | Wine version, VirtualBox window |
| 13:30 | app icons wall |
| 14:30 | ISO build, two bootloaders explained |
| 15:30 | interrupt and resume |
| 16:30 | BIOS boot |
| 17:00 | UEFI boot |
| 17:30 | Calamares install |
| 18:30 | table of failures |
| 19:30 | CTA |

---

## Thumbnail ideas

Three options, each readable at 120 px wide.

| # | Image | Text overlay |
|---|---|---|
| 1 | Terminal with a red error, then the finished desktop beside it | `IT FAILED. THEN IT WORKED.` |
| 2 | The full paper chain hanging off the desk, hand pointing at it | `1 LINK = 1 PACKAGE` |
| 3 | The ISO file with the size, on a black background | `THIS ONE FILE BOOTS ANY PC` |

Rules: no faces, no arrows, no more than four words. Test at small size before
you upload.

---

## 20 second close (19:40 - 20:00)

| On screen | Say this |
|---|---|
| Finished desktop, cursor idle | "The scripts and the notes are in the repo." |
| Show the repo path | "Start with the README. Run the host check first." |
| Cut to the chain, full length | "If you build it, tell me which package broke. I want the list." |
| Cut to black | "Link below. No rush." |

No bell, no "smash that like button". One sentence, then black.

---

## Shorts to cut from this video

| Short | Length | Hook frame |
|---|---|---|
| "One command, 60 packages" | 30 s | `pacman -Q` list scrolling |
| "I cut my build in half" | 20 s | scissors on a red link |
| "BIOS and UEFI from one file" | 25 s | two QEMU boot menus |
| "Frozen dinner vs cooking" | 20 s | the paper diagram |
| "Resume: kill it and re-run" | 30 s | Ctrl-C, then the same command skipping steps |

---

## What to have ready before you record

* 40 GB free and a timer you can film.
* Two QEMU windows ready: one with `-bios` legacy, one with UEFI.
* Paper strips cut in advance. Sixty of them. Yes, sixty.
* The `blfs.sh` menu already opened once, so the terminal is warm and there are
  no first-run surprises on camera.
* A second terminal with `tail -f logs/pkg/<name>.log` ready for the failure
  chapter.
* The ISO path written on a sticky note, so you do not read paths off screen.

---

## Small things that keep people watching

* Say the package count out loud at every chapter break. Numbers move.
* Never apologise for the build time. The time is the subject.
* When a build fails, show the exact line. Then show the fix. Do not narrate
  around it.
* Keep the microphone close and the room quiet for the quiet chapters. The
  compiler noise is enough.
* Cut every "as you can see". Show it, do not say it.
