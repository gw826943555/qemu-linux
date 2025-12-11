SRC_DIR 		:= $(shell pwd)
CROSS_COMPILE 	:= aarch64-linux-gnu-

UBOOT_CONFIG 	:= qemu_arm64_defconfig
USE_BOOTARGS	:= "CONFIG_USE_BOOTARGS=y" 
BOOTCMD			:= "CONFIG_BOOTCOMMAND=\"booti 0x40400000 - 0x40000000\""
BOOTARGS		:= "CONFIG_BOOTARGS=\"console=ttyAMA0 earlycon=pl011,0x9000000 root=/dev/vda1 rw debug loglevel=9 nokaslr  kvm-arm.mode=protected \""

JOBS ?= $(shell nproc)

.PHONY: all u-boot.build u-boot.clean tf-a.build

all: u-boot.build tf-a.build

u-boot.build:
	export ARCH=aarch64 ; \
	export CROSS_COMPILE=$(CROSS_COMPILE) ; \
	cd $(SRC_DIR)/u-boot ;\
	echo $(USE_BOOTARGS) > qemu.cfg; \
	echo $(BOOTARGS) >> qemu.cfg; \
	echo $(BOOTCMD) >> qemu.cfg; \
	make -j $(JOBS)  $(UBOOT_CONFIG);\
	scripts/kconfig/merge_config.sh -m -O ./ .config qemu.cfg; \
	make -j $(JOBS)

u-boot.clean:
	make -C $(SRC_DIR)/u-boot clean 

tf-a.build:
	export CROSS_COMPILE=$(CROSS_COMPILE) ; \
	cd $(SRC_DIR)/arm-trusted-firmware ; \
	make PLAT=qemu DEBUG=1 BL33=$(SRC_DIR)/u-boot/u-boot.bin all fip V=1

tf-a.clean: 
	export CROSS_COMPILE=$(CROSS_COMPILE) ; \
	make PLAT=qemu -C $(SRC_DIR)/arm-trusted-firmware  realclean

linux.build:
	export ARCH=arm64 ; \
	export CROSS_COMPILE=$(CROSS_COMPILE) ; \
	cd $(SRC_DIR)/linux ; \
	make -j $(JOBS) defconfig ; \
	make -j $(JOBS) Image

linux.clean:
	make -C $(SRC_DIR)/linux clean

image:
	dd if=/dev/zero of=disk.img bs=1M count=256 ; \
	parted disk.img --script mklabel msdos ; \
	parted disk.img --script mkpart primary fat32 1MiB 100MiB; \
	parted disk.img --script mkpart primary ext4 100MiB 100%; \
	LOOP_DEVICE=$$(sudo losetup --show -fP disk.img) ; \
	sudo mkfs.vfat -F 32 $${LOOP_DEVICE}p1  ; \
	sudo mkfs.ext4 -L ROOT $${LOOP_DEVICE}p2 ; \
	MOUNT_DIR=$$(mktemp -d) ; \
	sudo mount $${LOOP_DEVICE}p1 $$MOUNT_DIR ; \
	sudo cp $(SRC_DIR)/linux/arch/arm64/boot/Image $$MOUNT_DIR/ ; \
	sudo umount $$MOUNT_DIR ; \
	sudo mount $${LOOP_DEVICE}p2 $$MOUNT_DIR ; \
	sudo cp -a $(SRC_DIR)/busybox/_install/* $$MOUNT_DIR/ ; \
	sudo umount $$MOUNT_DIR ; \
	sudo losetup -d $$LOOP_DEVICE ; \
	sudo rm -rf $$MOUNT_DIR

run:
	qemu-system-aarch64 \
		-M virt,virtualization=on,type=virt,secure=on \
		-nographic   \
	  	-cpu cortex-a53 -m 1G \
	    -smp 2 \
	    -bios $(SRC_DIR)/arm-trusted-firmware/build/qemu/debug/qemu_fw.bios

debug:
	qemu-system-aarch64 \
		-M virt,virtualization=on,type=virt,secure=on \
		-nographic   \
	  	-cpu max -nographic -m 1G \
	    -smp 2 \
	    -bios $(SRC_DIR)/arm-trusted-firmware/build/qemu/debug/qemu_fw.bios \
		-s -S