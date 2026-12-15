# =============================================================================
# Makefile - Siemens QuestaSim UVM Verification Flow for Dual-Core RV32I SoC
# Usage (on vm2 inside ~/RV32I/uvm/sim after `source ../env.sh`):
#   make compile
#   make run test_name=soc_full_selfcheck_test
#   make coverage test_name=soc_bootloader_test seed=202
#   make regress
#   make merge_cov && make report_cov
# =============================================================================

RV32I_ROOT ?= $(abspath $(CURDIR)/../..)
UVM_DIR    := $(RV32I_ROOT)/uvm
RTL_DIR    := $(RV32I_ROOT)/rtl
FW_DIR     := $(RV32I_ROOT)/firmware

LOG_DIR    := logs
COV_DIR    := cov

TOP        := tb_soc_uvm_top
VOPT_TOP   := vopt_soc_uvm_top

VLIB       := vlib
VMAP       := vmap
VLOG       := vlog
VOPT       := vopt
VSIM       := vsim
VCOVER     := vcover

# Runtime knobs (overridable on CLI)
test_name  ?= soc_full_selfcheck_test
seed       ?= 101
verbosity  ?= UVM_MEDIUM
fw_hex     ?=
app_hex    ?= $(FW_DIR)/apps/app_update.hex
boot_hex   ?= $(FW_DIR)/bootloader/bootloader.hex
full_hex   ?= $(FW_DIR)/tests/soc_full_test.hex
cov_hex    ?= $(FW_DIR)/tests/soc_cov_closure.hex
extra_args ?=

ifneq ($(strip $(fw_hex)),)
  FW_PLUSARG := +FW_HEX=$(fw_hex)
else
  FW_PLUSARG :=
endif

UVM_INCDIRS := \
	+incdir+$(UVM_DIR)/if \
	+incdir+$(UVM_DIR)/sva \
	+incdir+$(UVM_DIR)/tb \
	+incdir+$(UVM_DIR)/tb/tlm \
	+incdir+$(UVM_DIR)/tb/cfg \
	+incdir+$(UVM_DIR)/tb/agents/uart_agent \
	+incdir+$(UVM_DIR)/tb/agents/gpio_agent \
	+incdir+$(UVM_DIR)/tb/agents/spi_agent \
	+incdir+$(UVM_DIR)/tb/agents/sys_tap_agent \
	+incdir+$(UVM_DIR)/tb/env \
	+incdir+$(UVM_DIR)/tb/seq \
	+incdir+$(UVM_DIR)/tb/tests

.PHONY: all dirs clean compile vopt run coverage regress merge_cov report_cov help

all: compile

dirs:
	@mkdir -p $(LOG_DIR) $(COV_DIR)

compile: dirs
	$(VLIB) work
	$(VMAP) work work
	(cd $(RV32I_ROOT) && $(VLOG) -work $(CURDIR)/work +cover=bcesft -timescale 1ns/1ps \
		-l $(CURDIR)/$(LOG_DIR)/compile_dut.log \
		sim/sram_2k_macro.v -f rtl/filelist_soc.f)
	$(VLOG) -sv -timescale 1ns/1ps $(UVM_INCDIRS) -l $(LOG_DIR)/compile_if_sva.log \
		$(UVM_DIR)/if/soc_pin_if.sv \
		$(UVM_DIR)/if/soc_tap_if.sv \
		$(UVM_DIR)/sva/soc_sva.sv
	$(VLOG) -sv -timescale 1ns/1ps $(UVM_INCDIRS) -l $(LOG_DIR)/compile_uvm.log \
		$(UVM_DIR)/tb/soc_uvm_pkg.sv \
		$(UVM_DIR)/tb/tb_soc_uvm_top.sv
	@$(MAKE) vopt

vopt: dirs
	$(VOPT) +acc +cover=bcesft+soc_top. $(TOP) -o $(VOPT_TOP) -l $(LOG_DIR)/vopt.log

run: dirs
	$(VSIM) -c $(VOPT_TOP) -sv_seed $(seed) \
		+UVM_TESTNAME=$(test_name) \
		+UVM_VERBOSITY=$(verbosity) \
		+APP_HEX=$(app_hex) \
		+BOOT_HEX=$(boot_hex) \
		+FULL_HEX=$(full_hex) \
		+COV_HEX=$(cov_hex) \
		$(FW_PLUSARG) $(extra_args) \
		-l $(LOG_DIR)/$(test_name)_s$(seed).log \
		-do sim.do

coverage: dirs
	$(VSIM) -c -coverage $(VOPT_TOP) -sv_seed $(seed) \
		+UVM_TESTNAME=$(test_name) \
		+UVM_VERBOSITY=$(verbosity) \
		+APP_HEX=$(app_hex) \
		+BOOT_HEX=$(boot_hex) \
		+FULL_HEX=$(full_hex) \
		+COV_HEX=$(cov_hex) \
		$(FW_PLUSARG) $(extra_args) \
		-l $(LOG_DIR)/$(test_name)_cov_s$(seed).log \
		-do "set UCDB_FILE $(COV_DIR)/$(test_name)_s$(seed).ucdb; do cov.do"

regress: compile
	$(MAKE) coverage test_name=soc_full_selfcheck_test seed=101
	$(MAKE) coverage test_name=soc_bootloader_test     seed=202
	$(MAKE) coverage test_name=soc_random_stress_test  seed=301
	$(MAKE) coverage test_name=soc_random_stress_test  seed=302
	$(MAKE) coverage test_name=soc_random_stress_test  seed=303
	$(MAKE) coverage test_name=soc_cov_closure_test    seed=401
	$(MAKE) merge_cov
	$(MAKE) report_cov

merge_cov: dirs
	rm -f $(COV_DIR)/merged.ucdb
	$(VCOVER) merge $(COV_DIR)/merged.ucdb $(COV_DIR)/*.ucdb

report_cov: dirs
	$(VCOVER) report -summary $(COV_DIR)/merged.ucdb > $(COV_DIR)/cov_summary.rpt
	$(VCOVER) report -details -cvg $(COV_DIR)/merged.ucdb > $(COV_DIR)/cov_func_details.rpt
	$(VCOVER) report -details -codeAll $(COV_DIR)/merged.ucdb > $(COV_DIR)/cov_code_details.rpt
	$(VCOVER) report -assert -details $(COV_DIR)/merged.ucdb > $(COV_DIR)/cov_assert_details.rpt
	@echo "=================================================================="
	@echo "  MERGED COVERAGE SUMMARY ($(COV_DIR)/cov_summary.rpt)"
	@echo "=================================================================="
	@cat $(COV_DIR)/cov_summary.rpt

clean:
	rm -rf work transcript *.wlf *.ucdb design.* $(LOG_DIR)/*.log $(COV_DIR)/*.ucdb $(COV_DIR)/*.rpt

help:
	@echo "Targets: clean | compile | vopt | run | coverage | regress | merge_cov | report_cov"
	@echo "Tests  : soc_full_selfcheck_test | soc_bootloader_test | soc_random_stress_test"
	@echo "Example: make coverage test_name=soc_full_selfcheck_test seed=101"
