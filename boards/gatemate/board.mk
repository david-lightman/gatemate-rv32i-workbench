#
# GateMate (Olimex GateMateA1-EVB) Board Support
#
BOARD_DIR       := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
DEVICE          ?= CCGM1A1
BOARD           ?= olimex_gatemateevb
NEXTPNR_FLAGS   ?= --timing-allow-fail
CCF             ?= $(BOARD_DIR)/gatemate.ccf
BITSTREAM       ?= $(BUILD_DIR)/$(TOP).bin

$(BUILD_DIR)/$(TOP)_synth.json: $(SOC_V) rv32i.v $(FW_HEX)
	@mkdir -p $(BUILD_DIR)
	yosys -ql $(BUILD_DIR)/synth.log -p "read_verilog -defer -sv -I$(CURDIR) -I$(COMMON_DIR) -DFW_HEX=\"$(FW_HEX)\" $(SOC_V); synth_gatemate -top $(TOP) -luttree -nomx8 -vlog $(BUILD_DIR)/$(TOP)_synth.v -json $@"

$(BUILD_DIR)/impl.txt: $(BUILD_DIR)/$(TOP)_synth.json $(CCF)
	nextpnr-himbaechel --device $(DEVICE) --json $< -o ccf=$(CCF) -o out=$@ $(NEXTPNR_FLAGS)

$(BITSTREAM): $(BUILD_DIR)/impl.txt
	gmpack $< $@
	@echo "SUCCESS: Bitstream generated at $@"
