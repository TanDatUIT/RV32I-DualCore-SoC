// =============================================================================
// filelist_soc.f - SoC RTL file list for Genus synthesis
// -----------------------------------------------------------------------------
// NOTE: the SRAM hard macro model (sim/sram_2k_macro.v) is intentionally NOT
// listed here. Genus resolves sram_2k_macro from sram_2k_macro.lib, and the
// behavioural model must not be synthesised.
// =============================================================================

// RISC-V RV32I core
rtl/rv32i/rv32i_alu.v
rtl/rv32i/rv32i_regfile.v
rtl/rv32i/rv32i_core.v

// System bus / interconnect
rtl/bus/soc_bus.v

// Memory subsystem (adapts the 1RW hard macro to byte-enable stores)
rtl/mem/sram_ctrl.v

// Hardware accelerator (4x4 systolic MAC array + MMIO wrapper)
rtl/accel/pe.v
rtl/accel/accelerator_top.v
rtl/accel/accel_wrapper.v

// Peripherals
rtl/periph/soc_timer.v
rtl/periph/soc_uart.v
rtl/periph/soc_gpio.v

// Top level
rtl/soc_top.v
