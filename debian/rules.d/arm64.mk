KERNEL_BUILD_ARCH   = arm64
KERNEL_HEADER_ARCH  = $(KERNEL_BUILD_ARCH)
KERNEL_BUILD_IMAGE  = vmlinuz.efi
KERNEL_IMAGE_PATH   = arch/$(KERNEL_BUILD_ARCH)/boot/$(KERNEL_BUILD_IMAGE)
KERNEL_INSTALL_FILE = vmlinuz
GRUB_RECOMMENDS     = grub-efi-arm64
# device tree vendor directories shipped in the kernel package (Apple Silicon boots via m1n1 + DT)
KERNEL_DTB_VENDORS  = apple
