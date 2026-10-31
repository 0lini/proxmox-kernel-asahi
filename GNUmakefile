# SPDX-License-Identifier: GPL-2.0
# GNU make reads GNUmakefile in preference to Makefile, use that to make
# the Proxmox packaging targets available at the top level without
# modifying the kernel Makefile. All other goals are forwarded to the
# kernel Makefile in a single sub-make, the same dispatch idiom kbuild
# itself uses for its output directory wrappers.

PMX_PACKAGING_TARGETS := deb dsc sbuild upload abiupdate updateconfig update \
	fwcheck abicheck

pmx-goals := $(filter $(PMX_PACKAGING_TARGETS), $(MAKECMDGOALS))
kernel-goals := $(filter-out $(PMX_PACKAGING_TARGETS), $(MAKECMDGOALS))

# The kernel's mrproper removes a top-level debian directory in the output
# directory. The carried kbuild patch stopping that is only applied on the
# patch-queue branch and in package builds, so refuse to wipe the packaging
# in an unpatched tree; cleaning a separate O= or KBUILD_OUTPUT directory is
# safe. Resolve the output directory like the kernel Makefile does: only a
# command line O= counts, even an empty one, and symlinks are resolved.
ifeq ("$(origin O)", "command line")
pmx-output := $(O)
else
pmx-output := $(KBUILD_OUTPUT)
endif
ifneq ($(filter mrproper distclean, $(kernel-goals)),)
ifeq ($(realpath $(or $(pmx-output),.)),$(realpath .))
ifneq ($(shell awk '/^MRPROPER_FILES[ \t]*\+?=/ { f = 1 } \
	f && / debian( |$$)/ { print "y"; exit } f && !/\\$$/ { f = 0 }' Makefile),)
$(error make $(filter mrproper distclean, $(kernel-goals)) would remove debian/ in this \
	unpatched tree, use 'gbp pq switch' to get to the patched tree first)
endif
endif
endif

.PHONY: __all __pmx-make __kernel-make $(MAKECMDGOALS)

__all: __kernel-make

$(pmx-goals): __pmx-make
	@:

$(kernel-goals): __kernel-make
	@:

__pmx-make:
	$(MAKE) -f debian/rules $(pmx-goals)

__kernel-make:
	$(MAKE) -f Makefile $(kernel-goals)
