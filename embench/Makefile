# Run one Embench-IoT program on the simulated processor

# Program name and Embench-IoT sources
APP ?= crc32
EMBENCH ?= embench-iot

# CPU ISA
MARCH ?= rv32imc_zicsr_zifencei

APP_SRC = main.c $(EMBENCH)/support/beebsc.c $(wildcard $(EMBENCH)/src/$(APP)/*.c $(APP)/*.[cS])
APP_INC = -I $(EMBENCH)/support
USER_FLAGS += -std=gnu17 -DGLOBAL_SCALE_FACTOR=1 -DUART0_SIM_MODE

# Processor memory sizes, see embench_tb.vhd
USER_FLAGS += -Wl,--defsym,__neorv32_rom_size=256k -Wl,--defsym,__neorv32_ram_size=64k

# The pass threshold of xgboost is zero at this scale; check the number of correct predictions instead
ifeq ($(APP),xgboost)
USER_FLAGS += -DEXPECTED=126
endif

NEORV32_HOME ?= ..
include $(NEORV32_HOME)/sw/common/common.mk

RTL = $(subst $$NEORV32_HOME,$(NEORV32_HOME),$(shell cat $(NEORV32_HOME)/rtl/file_list_core.f))

run: install
	nvc --std=2008 --work=neorv32:$(BUILD_DIR)/neorv32 -a $(RTL) embench_tb.vhd -e -gRISCV_ISA_Zcmp=$(if $(findstring zcmp,$(MARCH)),true,false) -j embench_tb -r
