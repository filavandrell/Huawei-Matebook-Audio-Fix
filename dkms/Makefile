# Out-of-tree build of snd-acp-legacy-mach with the Huawei MateBook fixes.
#
# The module shares struct layouts (acp-mach.h, acp_common.h) with the
# in-tree snd-acp-mach module, so it MUST be built from sources of the same
# kernel series as the target kernel. Each supported series has its own
# source snapshot in src-<major>.<minor>/. There is deliberately no fallback:
# for an unknown series the build fails and the in-tree driver stays in use.
# Keep the series list in sync with BUILD_EXCLUSIVE_KERNEL in dkms.conf.

# Detect the kbuild pass with KBUILD_EXTMOD (set only by kbuild, to the
# absolute module dir). Not KERNELRELEASE: DKMS passes that on the command
# line of the first pass too.
ifneq ($(KBUILD_EXTMOD),)
# --- second pass: invoked by kbuild, KERNELRELEASE is the target kernel ---
KSERIES := $(word 1,$(subst ., ,$(KERNELRELEASE))).$(word 2,$(subst ., ,$(KERNELRELEASE)))
SRC     := src-$(KSERIES)

ifeq ($(wildcard $(KBUILD_EXTMOD)/$(SRC)/acp-legacy-mach.c),)
$(error No source snapshot $(SRC)/ for kernel $(KERNELRELEASE). Refusing to build (see CHANGELOG.md, "Porting to a new kernel series"))
endif

obj-m += snd-acp-legacy-mach.o
snd-acp-legacy-mach-y := $(SRC)/acp-legacy-mach.o $(SRC)/acp3x-es83xx/acp3x-es83xx.o

else
# --- first pass: plain `make` in this directory ---
KDIR ?= /lib/modules/$(shell uname -r)/build

all:
	$(MAKE) -C $(KDIR) M=$(CURDIR) modules

clean:
	$(MAKE) -C $(KDIR) M=$(CURDIR) clean
endif
