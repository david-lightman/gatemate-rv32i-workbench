#
# Shared Build Rules for projects/<phase>/Makefile
#
COMMON_DIR      := $(abspath $(dir $(lastword $(MAKEFILE_LIST))))
BOARDS_DIR      := $(abspath $(COMMON_DIR)/../boards)
BOARD_NAME      ?= gatemate
TOP             ?= soc_workbench
BUILD_DIR       ?= build
SOC_V           ?= $(COMMON_DIR)/soc_workbench.v
FW_HEX          ?= $(COMMON_DIR)/firmware/firmware.hex

.PHONY: all bitstream clean

all: bitstream

include $(BOARDS_DIR)/$(BOARD_NAME)/board.mk

bitstream: $(BITSTREAM)

clean:
	rm -rf $(BUILD_DIR)
