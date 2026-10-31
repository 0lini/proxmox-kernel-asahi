# Proxmox Kernel Packaging

This branch builds the Proxmox kernel packages from a plain upstream Linux tree with
git-buildpackage (gbp):

- the tree is an upstream release tag plus debian/; outside debian/ it only differs from the tag in
  .gitignore, .gitmodules and the GNUmakefile wrapper
- downstream kernel patches are a quilt series in debian/patches, edited as git commits through
  `gbp pq`
- debian/changelog is the source of all version information, debian/gbp.conf configures gbp
- the OpenZFS modules come from the zfsonlinux packaging repository, a submodule at
  debian/zfsonlinux

## Branches and Tags

Remotes usually configured in a working clone:

- origin: the Proxmox kernel repository
- torvalds: git://git.kernel.org/pub/scm/linux/kernel/git/torvalds/linux.git
- stable: git://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git

The Proxmox kernel repository holds:

- one packaging branch per kernel series, proxmox/<major>.<minor>, for example proxmox/7.3
- master and the stable branches linux-<major>.<minor>.y as unmodified mirrors of upstream, for
  reference
- the upstream release tags, like v7.2.10 or v7.3-rc5, which gbp needs to generate the orig tarball
- release tags proxmox/<version>, created with `gbp tag`; as git does not allow `~` in ref names, it
  gets mangled to `_`, for example proxmox/7.3_rc5-1

Published branches and tags are never rewritten. The upstream release tags get merged into the
packaging branch of their series, whose tree is never patched, so `git log -p -- debian/patches`
shows the whole history of the downstream delta.

## Working on Patches

    gbp pq import       # switch to patch-queue/proxmox/7.3, one commit
                        # per patch on top of the packaging branch
    # edit with plain git: cherry-pick, commit --fixup, rebase -i, ...
    gbp pq export       # back on proxmox/7.3, debian/patches updated
    git add debian/patches && git commit -s

`gbp pq switch` toggles between both branches. The patch-queue branch is disposable,
`gbp pq import --force` recreates it from debian/patches. gbp names the patch files after the commit
subjects and numbers them by their position in the series, renumbering them on every export, so
inserting a patch renames the following ones. An imported patch keeps its name, apart from the
number, through a `Gbp-Pq: Name` pseudo header in the commit message, which can also set a custom
name; `Gbp-Pq: Topic <dir>` puts a patch into a subdirectory.

For quick test builds of kernel changes, build directly on the patch-queue branch (copy a config
from debian/config/, then `make olddefconfig && make -j$(nproc)`). In the unpatched packaging tree,
`make mrproper` would delete debian/, as only a carried patch prevents that; the GNUmakefile refuses
it there unless O= or KBUILD_OUTPUT points to a separate output directory.

## Building

Install gbp and the build dependencies:

    apt install git-buildpackage devscripts
    mk-build-deps -ir debian/control

Then, on the packaging branch:

    make deb            # binary packages
    make dsc            # source package, `make sbuild` also builds it
    make upload         # upload, building first if no .changes exists
    make -n upload      # only print the commands

The GNUmakefile forwards these to debian/rules and all other goals to the kernel Makefile.
debian/rules runs `gbp buildpackage`, which exports the committed tree including submodules
(initializing them if needed) to build-output/proxmox-kernel-<series>-<upstream version>/ and builds
there. All artifacts, including the orig tarball that gbp generates from the upstream tag, end up in
the gitignored build-output/. A full build needs about 35 GB of disk space.

gbp exports HEAD and refuses to build with uncommitted changes or from another branch than the one
set in gbp.conf. To test changes before committing them, stage them and use
`make deb GBP_OPTS="--git-export=INDEX --git-ignore-new"`; --git-ignore-new alone skips both checks
but still builds HEAD. Avoid --git-export=WC, gbp then also exports ignored files like
build-output/.

`make upload` only rebuilds if no .changes file for the version exists, so after changing an already
built version, run `make deb` first.

The export is kept after the build. To continue a failed build, rerun it there without cleaning,
progress is tracked by stamp files below debian/build/stamps/:

    cd build-output/proxmox-kernel-7.3-7.3~rc4
    dpkg-buildpackage -b -uc -us -nc

A new export of the same upstream version moves the previous one to an .obsolete.<N> directory,
`debian/rules distclean` removes build-output/.

## Versions and Releases

The changelog's upstream version is the Debian form of the upstream tag: 7.3.1 for v7.3.1, 7.3 for
v7.3 and 7.3~rc4 for v7.3-rc4, so release candidates sort before the release. gbp maps it back to
the tag, and package builds refuse to run if it does not match the tree's kernel version. That
kernel version plus the Debian revision form the kernel release used in the package names, for
example 7.3.0-rc4-1-pve; the revision gets injected through CONFIG_LOCALVERSION.

Modules are signed per build, so every released revision is a new ABI. To release:

1. `DEBEMAIL="Proxmox Support Team <support@proxmox.com>" dch -v <upstream>-<revision>`, add the
   entries and set the distribution
2. `debian/rules debian/control` to regenerate debian/control from debian/control.in, as the binary
   package names contain the kernel release, and commit it with the changelog; dpkg reads the
   committed file, so builds refuse to run if it is outdated
3. `make deb`, then `debian/rules abiupdate` to commit the new ABI reference generated from the
   headers package in build-output/
4. `gbp tag`, then push the branch and the tag

The ABI check compares Module.symvers against debian/abi/abi-prev-*. It only fails on changes within
the same ABI, that is a rebuild without revision bump; symbols in debian/abi/abi-blacklist are
ignored and SKIPABI=1 turns failures into warnings.

The firmware check fails the build on any change between the modules' firmware references and
debian/fwlist/fwlist-previous-<arch>, see debian/build/fwlist.diff in the export; architectures
without such a baseline skip the check. Update pve-firmware if new firmware is referenced, then
commit the list the build wrote to debian/build/fwlist-<kernel release>-<arch> as the new baseline.
To continue the failed build instead of starting over, also copy it to the same baseline path inside
the export.

## Updating to a New Upstream Release

Merge the upstream tag, rebase the patch queue onto it, refresh the config and bump the version,
each in its own commit. `make update TAG=v7.3.1` runs these steps up to the version bump; if one
fails, continue from there by hand:

    gbp pq import --force           # sync the patch queue first
    gbp pq switch
    git fetch stable --tags
    git merge --signoff -m "update sources to v7.3.1" v7.3.1
    gbp pq rebase                   # resolve conflicts with git
    gbp pq export
    git add debian/patches && git commit -s -m "refresh patches for v7.3.1"
    gbp pq switch
    debian/rules updateconfig
    gbp pq switch
    git commit -s -m "update config for v7.3.1" debian/config
    DEBEMAIL="Proxmox Support Team <support@proxmox.com>" \
        dch -v 7.3.1-1 -D trixie --force-distribution "update sources to Linux 7.3.1."
    debian/rules debian/control
    git commit -s -m "bump version to 7.3.1-1" debian/changelog debian/control
    make deb

As the packaging tree is pristine, the merge only conflicts where upstream changes .gitignore. The
config refresh runs on the patch-queue branch, as options added by carried patches only exist there,
and only covers the architecture of the build host. Finish with the ABI update and tag from the
release steps above.

## New Kernel Series

Start the branch from the upstream tag and take over the packaging:

    git switch -c proxmox/7.4 v7.4
    git checkout proxmox/7.3 -- debian .gitmodules GNUmakefile
    git diff <7.3 upstream tag> proxmox/7.3 -- .gitignore | git apply

Set debian-branch in debian/gbp.conf, start a new debian/changelog for the proxmox-kernel-7.4 source
package, run `debian/rules debian/control`, check the zfsonlinux submodule supports the new kernel
and commit. Then move an up-to-date patch queue over with git, dropping patches that went upstream,
and export it:

    git rebase --onto proxmox/7.4 proxmox/7.3 patch-queue/proxmox/7.3
    git branch -m patch-queue/proxmox/7.3 patch-queue/proxmox/7.4
    gbp pq export
    git add debian/patches && git commit -s

Finally refresh the configs as for an upstream update and follow the release steps.

## Kernel Config

The full configs are committed as debian/config/config-<arch>. Like the kernel configs of the
pve-kernel repository they consist of the Ubuntu kernel config, from the 7.0 series, plus the
Proxmox overrides in debian/rules.d/config-common.opts and config-<arch>.opts. Every build and every
`debian/rules updateconfig` applies these overrides again via scripts/config, followed by
`make olddefconfig`, so they take precedence over the committed config. Make intentional changes in
the .opts files and fold them into the committed config with `debian/rules updateconfig`.

updateconfig lists the options that are new to the committed config before `make olddefconfig`
applies their Kconfig defaults, which leave most new drivers disabled. Review that list on every
refresh and enable what the products or workstations need through the .opts files.

Kconfig silently disables options whose tools are missing, like BTF without pahole or the Rust-based
drivers without a Rust toolchain, and later refreshes keep them disabled. updateconfig therefore
refuses to run without these build dependencies.

## ZFS

zfs.ko and spl.ko are built from the zfsonlinux submodule, which tracks upstream OpenZFS as its own
nested submodule, and shipped in the kernel image package below /usr/lib/modules/<kernel
release>/zfs/. To update ZFS, or to add compatibility fixes for a new kernel, change zfsonlinux and
bump the submodule here.

## Secure Boot

The kernel image is not signed here. The build produces a proxmox-kernel-<kernel
release>-signed-template package, from which the Proxmox signing service builds the signed package
(see debian/signing-template/). Modules are signed during the build with an ephemeral key that is
embedded in the kernel and deleted afterwards. The carried lockdown patches lock the kernel down
when booted with Secure Boot enabled.

## Debug Kernel

The pkg.proxmox-kernel.debug build profile, for example set through DEB_BUILD_PROFILES, adds a
-dbgsym package with unstripped vmlinux and modules for crash and kdump-tools. It only matches the
kernel from the same build.

## Watchdog Blacklist

It is undefined which device would end up as /dev/watchdog, so all watchdog modules are blacklisted
through /usr/lib/modprobe.d/blacklist_proxmox-kernel-<kernel release>.conf, generated from the
modules actually built. Users enable a specific one through /etc/modules.

## Related Packages

- proxmox-ve: top level meta package, depends on the default kernel series meta package
- proxmox-kernel-X.Y and proxmox-headers-X.Y: series meta packages built here, depending on the
  latest kernel of the series
- pve-firmware: firmware for all released Proxmox kernels
