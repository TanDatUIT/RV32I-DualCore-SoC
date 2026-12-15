# =============================================================================
# Firmware: soc_cov_closure.s
# Project : Dual-Core RV32I SoC UVM Coverage Closure (Step 6: 70.01% -> >85%)
# Base    : 0x0000_0000 (I-SRAM 4 KB; code+rodata kept strictly < 0x0000_0E00)
# Scratch : I-SRAM app region 0x0000_0E00, D-SRAM 0x0000_1400..0x0000_17FF
#
# Targets ALL functional coverage holes, SVA assertions/directives & RTL code:
#   1. cg_security_wdt : <unlocked,boot_region>, <locked,app_region>,
#                        kick_bad_key, kick_ok, expired_rst, expired_w1c
#                        + SVA ast_boot_lock_no_isram_we (11/11 Assertions)
#   2. cg_rv32i_hazards: blt/bge/bltu/bgeu (taken & not-taken), full ALU R/I,
#                        fwd_exmem, fwd_memwb, wb_to_id, load-use & jal-after-mem
#   3. cg_sram_rmw     : ALL 8 access types (rd/sw/sh0/sh2/sb0..3) on BOTH
#                        D-SRAM (0x1400) & I-SRAM (0x0900) under no_contend AND
#                        dual-core contention (isram_if_dbus & dsram_par_if)
#   4. cg_npu_post     : reg_data (A_DATA/B_DATA), {-128, neg, 0, pos, 127},
#                        sh_zero/sh_med/sh_large, all 20 cx_post_sign bins
#   5. cg_spi_master   : all 40 cx_spi bins (4 modes x {manual,auto} x 5 pats)
#                        + all 4 clkdiv bins (0, 1, 2, 4)
#   6. cg_dma_bus      : all 36 cx_dma_cross bins (4 inc x 5 len x contend)
#                        + DMA self-hit protection + unmapped bus decode
#   7. cg_dualcore_smp : HART_ID by DMA, c1_disabled, c1_rst_pulse,
#                        mbox01_rd_noclr, mbox10_rd_noclr, <m_dma,win_dma,locked>,
#                        all3_req + SVA cov_rr_3way_contend (4/4 Directives)
#   8. Peripherals/CPU1: Timer (periodic + one-shot), CRC32 (BYTE/WORD/RAW/RES),
#                        UART TX/RX, GPIO toggle sweep, Core 1 full ALU/branch
# =============================================================================

.globl _start
_start:
    li   s0, 0x20000200        # GPIO
    li   s1, 0x20000500        # SysCtrl
    li   s2, 0x00001000        # D-SRAM base
    li   s3, 0x10000000        # Mini-NPU
    li   s4, 0x10000100        # DMA
    li   s5, 0x20000300        # HW CRC32
    li   s6, 0x20000400        # SPI Master
    li   s7, 0x20000000        # Timer
    li   s8, 0x20000100        # UART
    li   s9, 0x00000E00        # I-SRAM app-region scratch (>= 0x200, > code end)

    # Cold boot vs Post-Watchdog reboot check
    lw   t0, 4(s1)             # WDT_CTRL
    andi t0, t0, 2             # bit[1] = wdt_expired
    bne  t0, zero, post_wdt_reboot

# =============================================================================
# SECTION 1: Unlocked Boot-Region Write + Full RV32I ALU/Branches/Hazards
# =============================================================================
    li   t6, 0xDE11

    # 1a. Safe write to Boot Region (0x0000_01F0) while BOOT_LOCK == 0
    #     Covers cg_security_wdt <unlocked, boot_region> without corrupting code
    lw   t0, 0x1F0(zero)
    sw   t0, 0x1F0(zero)
    #     Also write App Region (0x0000_0900) while BOOT_LOCK == 0
    li   t0, 0x12345678
    sw   t0, 0(s9)

    # 1b. Complete RV32I R-type & I-type ALU operations with high-toggle values
    li   t0, 0xAAAA5555
    li   t1, 0x5555AAAA
    add  t2, t0, t1            # 0xFFFFFFFF (-1)
    addi t3, zero, -1
    bne  t2, t3, test_fail
    sub  t2, t1, t0            # 0xAAAB5555
    xor  t3, t0, t1            # 0xFFFFFFFF
    or   t4, t0, t1            # 0xFFFFFFFF
    and  t5, t0, t1            # 0x00000000
    bne  t5, zero, test_fail
    addi t5, zero, 4
    sll  t2, t1, t5
    srl  t2, t0, t5
    sra  t2, t0, t5
    slt  t2, t0, t1            # neg < pos -> 1
    beq  t2, zero, test_fail
    sltu t2, t0, t1            # 0xAAAA5555 < 0x5555AAAA -> 0
    bne  t2, zero, test_fail

    # I-type arithmetic & shifts
    slti  t2, t0, 0            # neg < 0 -> 1
    beq   t2, zero, test_fail
    sltiu t2, t0, 1            # 0xAAAA5555 < 1 -> 0
    bne   t2, zero, test_fail
    xori  t2, t1, -1
    ori   t2, t2, 0x55
    andi  t2, t2, 0xFF
    slli  t2, t2, 3
    srli  t2, t2, 1
    srai  t2, t0, 4
    auipc t2, 0
    beq   t2, zero, test_fail

    # 1c. All 6 RV32I branch types: BOTH taken and not-taken
    li   t0, -5                # 0xFFFFFFFB
    li   t1, 3
    # BEQ not-taken & taken
    beq  t0, t1, test_fail
    beq  t1, t1, br_beq_ok
    j    test_fail
br_beq_ok:
    # BNE not-taken & taken
    bne  t1, t1, test_fail
    bne  t0, t1, br_bne_ok
    j    test_fail
br_bne_ok:
    # BLT not-taken & taken (signed: -5 < 3)
    blt  t1, t0, test_fail
    blt  t0, t1, br_blt_ok
    j    test_fail
br_blt_ok:
    # BGE not-taken & taken (signed: 3 >= -5)
    bge  t0, t1, test_fail
    bge  t1, t0, br_bge_ok
    j    test_fail
br_bge_ok:
    # BLTU not-taken & taken (unsigned: 3 < 0xFFFFFFFB)
    bltu t0, t1, test_fail
    bltu t1, t0, br_bltu_ok
    j    test_fail
br_bltu_ok:
    # BGEU not-taken & taken (unsigned: 0xFFFFFFFB >= 3)
    bgeu t1, t0, test_fail
    bgeu t0, t1, br_bgeu_ok
    j    test_fail
br_bgeu_ok:

    # 1d. Forwarding, Load-Use & JAL/JALR-after-MEM sequences
    li   t0, 0x11223344
    sw   t0, 0x400(s2)
    jal  ra, fn_ret_ok
    lw   t1, 0x400(s2)
    add  t2, t1, t0            # load-use -> alu_r
    lw   t1, 0x400(s2)
    addi t2, t1, 1             # load-use -> alu_i
    lw   t1, 0x400(s2)
    sw   t1, 0x404(s2)         # load-use -> store
    lw   t1, 0x400(s2)
    beq  t1, zero, test_fail   # load-use -> branch
    la   t2, fn_ret_ok
    sw   t2, 0x408(s2)
    lw   t1, 0x408(s2)
    jalr ra, t1, 0             # load-use + jalr-after-mem
    # Self-forwarding patterns (EX-MEM & MEM-WB across opcodes)
    addi t0, zero, 5
    add  t0, t0, t0
    auipc t3, 0
    add  t0, t0, t0
    add  t1, t0, t0
    la   t2, fn_ret_ok
    jalr ra, t2, 0

# =============================================================================
# SECTION 2: Single-Core SRAM RMW (no_contend) on D-SRAM (0x1400) & I-SRAM (0x0900)
# =============================================================================
    li   t6, 0xDE12

    addi a0, s2, 0x400         # D-SRAM 0x0000_1400
    jal  ra, fn_sram_rmw_all
    mv   a0, s9                # I-SRAM 0x0000_0900 (covers u_isram_ctrl RMW FSM!)
    jal  ra, fn_sram_rmw_all

    # Exercise all 4 byte offsets (lb/lbu) & both halfword offsets (lh/lhu)
    lb   t0, 0x400(s2)
    lbu  t1, 0x401(s2)
    lb   t2, 0x402(s2)
    lbu  t3, 0x403(s2)
    lh   t4, 0x400(s2)
    lhu  t5, 0x402(s2)
    li   a1, 0xDDCC
    bne  t5, a1, test_fail

# =============================================================================
# SECTION 3: Security BOOT_LOCK + App Write (SVA 11/11) + WDT Kick Good/Bad
# =============================================================================
    li   t6, 0xDE13

    # 3a. Engage BOOT_LOCK = 1
    lw   t3, 0(zero)
    addi t0, zero, 1
    sw   t0, 0(s1)             # BOOT_LOCK = 1
    sw   zero, 0(zero)         # Illegal write to 0x0000_0000 -> blocked
    lw   t4, 0(zero)
    bne  t3, t4, test_fail
    lw   t1, 0(s1)             # Check boot_viol == 1
    andi t1, t1, 2
    beq  t1, zero, test_fail

    # 3b. Legal write to I-SRAM App Region (0x0000_0900) while BOOT_LOCK == 1
    #     Covers cg_security_wdt <locked, app_region> AND SVA ast_boot_lock_no_isram_we!
    li   t0, 0xCAFEBABE
    sw   t0, 0(s9)
    lw   t1, 0(s9)
    bne  t1, t0, test_fail

    # 3c. WDT_LOAD toggle + WDT Kick Bad Key + WDT Kick Good Key
    li   t0, 0x55555555
    sw   t0, 8(s1)             # WDT_LOAD
    li   t0, 0xAAAAAAAA
    sw   t0, 8(s1)
    li   t0, 1000
    sw   t0, 8(s1)
    lw   t1, 8(s1)             # Read WDT_LOAD
    bne  t1, t0, test_fail
    lw   t1, 16(s1)            # Read WDT_CNT
    addi t0, zero, 1
    sw   t0, 4(s1)             # WDT_CTRL.en = 1
    li   t0, 0x12345678
    sw   t0, 12(s1)            # WDT_KICK bad key (kick_bad_key)
    li   t0, 0x5A5AA5A5
    sw   t0, 12(s1)            # WDT_KICK good key (kick_ok)
    sw   zero, 4(s1)           # Disable WDT until Stage 1 end

    # 3d. PERF_CTRL read/disable/clear/enable coverage
    lw   t0, 0x14(s1)
    sw   zero, 0x14(s1)        # pause perf
    addi t0, zero, 3
    sw   t0, 0x14(s1)          # clear + enable perf
    addi t0, zero, 1
    sw   t0, 0x14(s1)

# =============================================================================
# SECTION 4: Mini-NPU cg_npu_post 100% Closure
#   - reg_data path (A_DATA / B_DATA) with {-128, neg, 0, pos, 127}
#   - All 5 acc_sign bins x all 4 (relu, clamp8) combos + sh_zero/sh_med/sh_large
# =============================================================================
    li   t6, 0xDE14

    # Exercise CTRL.clear (bit 1) and read-mux registers
    addi t0, zero, 2
    sw   t0, 0(s3)
    sw   zero, 0x08(s3)        # A_IDX = 0
    sw   zero, 0x10(s3)        # B_IDX = 0
    lw   t0, 0x08(s3)
    lw   t0, 0x0C(s3)
    lw   t0, 0x10(s3)
    lw   t0, 0x14(s3)
    lw   t0, 0x18(s3)
    lw   t0, 0x20(s3)

    # Load 16 bytes of Matrix A via A_DATA (0x0C)
    la   t2, tbl_npu_a
    addi t3, zero, 16
npu_load_a:
    lbu  t0, 0(t2)
    sw   t0, 0x0C(s3)
    addi t2, t2, 1
    addi t3, t3, -1
    bne  t3, zero, npu_load_a

    # Load 16 bytes of Matrix B via B_DATA (0x14)
    la   t2, tbl_npu_b
    addi t3, zero, 16
npu_load_b:
    lbu  t0, 0(t2)
    sw   t0, 0x14(s3)
    addi t2, t2, 1
    addi t3, t3, -1
    bne  t3, zero, npu_load_b

    # Start Mini-NPU and poll done
    addi t0, zero, 1
    sw   t0, 0(s3)
npu_wait_done:
    lw   t1, 4(s3)
    andi t1, t1, 2
    beq  t1, zero, npu_wait_done

    # Spot-check key raw accumulators via R_DATA:
    # C[0][0]=-256 (0x00), C[0][1]=-10 (0x04), C[0][2]=0 (0x08),
    # C[0][3]=20 (0x0C), C[1][0]=254 (0x01)
    sw   zero, 0x18(s3)
    lw   t1, 0x1C(s3)
    li   t2, -256
    bne  t1, t2, test_fail
    addi t0, zero, 0x08
    sw   t0, 0x18(s3)
    lw   t1, 0x1C(s3)
    bne  t1, zero, test_fail
    addi t0, zero, 0x01
    sw   t0, 0x18(s3)
    lw   t1, 0x1C(s3)
    li   t2, 254
    bne  t1, t2, test_fail

    # Sweep all 4 (relu, clamp8) POST_CFG modes across all 5 sign bins
    # POST_CFG table: 0x00 (r0,s0,c0), 0x20 (r0,s0,c1), 0x0D (r1,s6,c0), 0x25 (r1,s2,c1)
    la   a2, tbl_npu_post
    addi a3, zero, 4
npu_post_outer:
    lbu  t0, 0(a2)
    sw   t0, 0x20(s3)          # POST_CFG
    la   a4, tbl_npu_ridx
    addi a5, zero, 5
npu_post_inner:
    lbu  t1, 0(a4)
    sw   t1, 0x18(s3)          # R_IDX
    lw   t2, 0x24(s3)          # R_POST (verified by UVM Scoreboard!)
    addi a4, a4, 1
    addi a5, a5, -1
    bne  a5, zero, npu_post_inner
    addi a2, a2, 1
    addi a3, a3, -1
    bne  a3, zero, npu_post_outer

    # Also exercise A_PACK / B_PACK (dma_pack path) with extreme values
    sw   zero, 0x08(s3)
    sw   zero, 0x10(s3)
    li   t0, 0x7F010080        # {127, 1, 0, -128}
    sw   t0, 0x28(s3)
    sw   t0, 0x2C(s3)

# =============================================================================
# SECTION 5: SPI Master cg_spi_master 100% Closure
#   4 modes x {manual_cs, auto_cs} x {0x00, 0xFF, 0xA5, 0x5A, 0x3C}
#   clkdiv: mode0->0 (div_0), mode1->1 (div_1), mode2->2 (div_2_3), mode3->4 (div_ge4)
# =============================================================================
    li   t6, 0xDE15

    la   s10, tbl_spi_div      # 4 clkdiv bytes: 0, 1, 2, 4
    addi s11, zero, 0          # mode = 0..3
spi_mode_loop:
    lbu  a2, 0(s10)            # clkdiv
    slli a2, a2, 8             # clkdiv << 8
    slli a3, s11, 1            # mode << 1 (cpha=bit2, cpol=bit1)
    or   a2, a2, a3
    ori  a2, a2, 1             # a2 = (clkdiv<<8) | (mode<<1) | en=1

    # Inner loop: a4 = cs_auto (0 = manual_cs, 1 = auto_cs)
    addi a4, zero, 0
spi_cs_loop:
    slli t0, a4, 3             # cs_auto << 3
    or   a5, a2, t0            # a5 = CTRL with cs_manual=0
    ori  t1, a5, 0x10          # t1 = CTRL with cs_manual=1 (CS_n HIGH)
    # First configure mode/clkdiv with CS_n HIGH (clean CPOL idle transition)
    sw   t1, 12(s6)
    lw   t2, 12(s6)            # Read SPI.CTRL (read-mux coverage)
    # If manual_cs (a4==0), assert CS_n LOW via cs_manual=0
    bne  a4, zero, spi_cs_ready
    sw   a5, 12(s6)
spi_cs_ready:
    # Loop over 5 data patterns: 0x00, 0xFF, 0xA5, 0x5A, 0x3C
    la   a6, tbl_spi_pat
    addi a7, zero, 5
spi_pat_loop:
    lbu  t3, 0(a6)
    sw   t3, 0(s6)             # SPI.TXDATA
spi_poll_busy:
    lw   t4, 8(s6)             # SPI.STATUS
    andi t5, t4, 1
    bne  t5, zero, spi_poll_busy
    andi t5, t4, 2             # rx_valid
    beq  t5, zero, test_fail
    lw   t4, 4(s6)             # SPI.RXDATA
    bne  t4, t3, test_fail
    addi a6, a6, 1
    addi a7, a7, -1
    bne  a7, zero, spi_pat_loop

    # If manual_cs, deassert CS_n HIGH after burst
    bne  a4, zero, spi_cs_next
    sw   t1, 12(s6)
spi_cs_next:
    addi a4, a4, 1
    addi t0, zero, 2
    blt  a4, t0, spi_cs_loop

    addi s10, s10, 1
    addi s11, s11, 1
    addi t0, zero, 4
    blt  s11, t0, spi_mode_loop

# =============================================================================
# SECTION 6: Timer (Periodic + One-Shot), CRC32, UART TX/RX, GPIO Sweep
# =============================================================================
    li   t6, 0xDE16

    # 6a. Timer toggle + Periodic mode + One-shot mode
    li   t0, 0xFFFFFFFF
    sw   t0, 4(s7)
    li   t0, 0x55555555
    sw   t0, 4(s7)
    li   t0, 0xAAAAAAAA
    sw   t0, 4(s7)
    addi t0, zero, 6
    sw   t0, 4(s7)             # LOAD = 6
    lw   t1, 4(s7)             # Read LOAD
    bne  t1, t0, test_fail
    addi t0, zero, 3
    sw   t0, 0(s7)             # CTRL = en=1, periodic=1
    lw   t1, 0(s7)             # Read CTRL
    lw   t1, 12(s7)            # Default offset read
    addi t2, zero, 20
tmr_per_wait:
    lw   t1, 8(s7)             # Read COUNT while periodic wraps around
    addi t2, t2, -1
    bne  t2, zero, tmr_per_wait
    sw   zero, 0(s7)           # Stop periodic timer
    addi t0, zero, 8
    sw   t0, 4(s7)
    addi t0, zero, 1
    sw   t0, 0(s7)             # One-shot mode
tmr_one_wait:
    lw   t1, 0(s7)
    andi t1, t1, 1
    bne  t1, zero, tmr_one_wait
    lw   t1, 8(s7)
    bne  t1, zero, test_fail

    # 6b. HW CRC32: CTRL=0, CTRL=1, DATA_BYTE, DATA_WORD, RESULT, RAW
    sw   zero, 0(s5)           # CTRL bit0=0
    addi t0, zero, 1
    sw   t0, 0(s5)             # INIT
    sw   zero, 4(s5)           # DATA_BYTE 0x00
    addi t0, zero, 0xFF
    sw   t0, 4(s5)             # DATA_BYTE 0xFF
    addi t0, zero, 0x55
    sw   t0, 4(s5)             # DATA_BYTE 0x55
    addi t0, zero, 0xAA
    sw   t0, 4(s5)             # DATA_BYTE 0xAA
    li   t0, 0x34333231
    sw   t0, 8(s5)             # DATA_WORD
    li   t0, 0xA55A5AA5
    sw   t0, 8(s5)             # DATA_WORD
    lw   t1, 12(s5)            # RESULT (checked by Scoreboard)
    lw   t2, 16(s5)            # RAW    (checked by Scoreboard)
    lw   t3, 20(s5)            # Default read
    xori t2, t2, -1            # ~RAW must equal RESULT
    bne  t1, t2, test_fail

    # 6c. UART TX high-toggle bytes (0x55, 0xAA) + read CTRL/STATUS/RXDATA
    addi t0, zero, 1
    sw   t0, 12(s8)            # UART.CTRL = 1
    lw   t1, 12(s8)            # Read CTRL
    lw   t1, 0(s8)             # Default read
    addi t0, zero, 0x55
    sw   t0, 0(s8)
uart_tx_w1:
    lw   t1, 8(s8)
    andi t1, t1, 1
    bne  t1, zero, uart_tx_w1
    addi t0, zero, 0xAA
    sw   t0, 0(s8)
uart_tx_w2:
    lw   t1, 8(s8)
    andi t1, t1, 1
    bne  t1, zero, uart_tx_w2
    # Drain UART RX if host sent a test byte
    lw   t1, 8(s8)
    andi t1, t1, 2
    beq  t1, zero, uart_rx_skip
    lw   t2, 4(s8)             # Read RXDATA (clears rx_valid)
uart_rx_skip:

    # 6d. GPIO OE / OUT / IN toggle sweep (avoid 0xDExx, 0xA55A, 0xBEEF!)
    sw   zero, 0(s0)           # RO DATA_IN write (default branch)
    lw   t0, 0(s0)             # Read DATA_IN
    li   t0, 0x5555
    sw   t0, 8(s0)             # OE  = 0x5555
    sw   t0, 4(s0)             # OUT = 0x5555
    lw   t1, 4(s0)
    lw   t2, 8(s0)
    bne  t1, t0, test_fail
    bne  t2, t0, test_fail
    li   t0, 0xAAAA
    sw   t0, 8(s0)             # OE  = 0xAAAA
    sw   t0, 4(s0)             # OUT = 0xAAAA
    li   t0, 0xFFFF
    sw   t0, 8(s0)             # OE  = 0xFFFF
    sw   zero, 4(s0)           # OUT = 0x0000
    li   t0, 0x5AA5
    sw   t0, 4(s0)             # OUT = 0x5AA5 (safe non-milestone pattern)
    sw   zero, 8(s0)           # OE  = 0x0000
    sw   zero, 4(s0)           # OUT = 0x0000
    lw   t1, 12(s0)            # Default read

# =============================================================================
# SECTION 7: Dual-Core SMP + Contended SRAM RMW + Full DMA Matrix + 3-Way Contend
# =============================================================================
    li   t6, 0xDE17

    # 7a. Init DMA source buffer at 0x1500..0x153F (16 words)
    addi t2, s2, 0x500
    li   t0, 0xA5A55A5A
    addi t3, zero, 16
dma_init_buf:
    sw   t0, 0(t2)
    xori t0, t0, -1
    addi t2, t2, 4
    addi t3, t3, -1
    bne  t3, zero, dma_init_buf

    # 7b. DMA len_0 across all 4 inc_modes (CTRL = 1, 3, 5, 7)
    li   t0, 0x00001500
    sw   t0, 8(s4)             # SRC
    li   t0, 0x00001600
    sw   t0, 12(s4)            # DST
    sw   zero, 16(s4)          # LEN = 0
    la   a2, tbl_dma_ctrl
    addi a3, zero, 4
dma_len0_loop:
    lbu  t0, 0(a2)
    sw   t0, 0(s4)
    lw   t1, 4(s4)             # STATUS: done must be 1 immediately
    andi t1, t1, 2
    beq  t1, zero, test_fail
    addi a2, a2, 1
    addi a3, a3, -1
    bne  a3, zero, dma_len0_loop

    # 7c. DMA reads SYS.HART_ID (0x2000_0524) -> 0x1700 (covers cp_hart_id_rd.dma!)
    li   t0, 0x20000524
    sw   t0, 8(s4)
    li   t0, 0x00001700
    sw   t0, 12(s4)
    addi t0, zero, 1
    sw   t0, 16(s4)
    addi t0, zero, 1           # fixed_fixed
    sw   t0, 0(s4)
dma_hart_wait:
    lw   t1, 4(s4)
    andi t1, t1, 2
    beq  t1, zero, dma_hart_wait
    lw   t1, 0x700(s2)
    addi t2, zero, 2           # DMA Master ID == 2
    bne  t1, t2, test_fail

    # 7d. DMA self-hit protection (SRC = 0x1000_0100) + DMA reg reads + unmapped read
    li   t0, 0x10000100
    sw   t0, 8(s4)
    li   t0, 0x00001704
    sw   t0, 12(s4)
    addi t0, zero, 1
    sw   t0, 16(s4)
    sw   t0, 0(s4)
dma_self_wait:
    lw   t1, 4(s4)
    andi t1, t1, 2
    beq  t1, zero, dma_self_wait
    lw   t1, 0x704(s2)
    bne  t1, zero, test_fail
    lw   t0, 0(s4)             # Read DMA CTRL/SRC/DST/LEN/default
    lw   t0, 8(s4)
    lw   t0, 12(s4)
    lw   t0, 16(s4)
    lw   t0, 20(s4)
    li   t0, 0x30000000        # Unmapped address read (w_sel_none)
    lw   t1, 0(t0)
    bne  t1, zero, test_fail

    # 7e. Setup Dual-Core IPC flags & Mailbox 0->1
    sw   zero, 0x720(s2)       # c1_cmd = 0 (Phase A: self-test + I-Fetch spin)
    sw   zero, 0x724(s2)       # c1_phase1_done = 0
    sw   zero, 0x728(s2)       # c1_phase2_ready = 0
    sw   zero, 0x72C(s2)       # c1_all_done = 0

    li   t0, 0xCAFE1234
    sw   t0, 0x34(s1)          # MBOX_0TO1 = 0xCAFE1234
    # Core 0 reads MBOX_0TO1 -> covers mbox01_rd_noclr (valid stays 1!)
    lw   t1, 0x34(s1)
    bne  t1, t0, test_fail
    lw   t1, 0x28(s1)
    andi t1, t1, 0x20
    beq  t1, zero, test_fail

    # Launch Core 1 at core1_cov_entry
    la   t0, core1_cov_entry
    sw   t0, 0x2C(s1)          # CORE1_BOOT_PC
    lw   t1, 0x2C(s1)          # Read back CORE1_BOOT_PC
    bne  t1, t0, test_fail
    addi t0, zero, 1
    sw   t0, 0x28(s1)          # CORE1_CTRL.en = 1

    # Wait for Core 1 Phase A completion (self-test done, now spinning I-Fetch!)
c0_wait_p1:
    lw   t0, 0x724(s2)
    beq  t0, zero, c0_wait_p1

    # Verify Core 1's MBOX_1TO0 reply (auto-clears valid)
    lw   t1, 0x38(s1)
    li   t2, 0x55AA1234
    bne  t1, t2, test_fail

    # 7f. Contended SRAM RMW while Core 1 is continuously fetching I-SRAM!
    #     Covers ALL 8 <isram, *, isram_if_dbus> & ALL 8 <dsram, *, dsram_par_if>
    addi s10, zero, 6
c0_isram_con_loop:
    mv   a0, s9                # I-SRAM 0x0000_0900
    jal  ra, fn_sram_rmw_all
    addi s10, s10, -1
    bne  s10, zero, c0_isram_con_loop

    addi s10, zero, 12
c0_dsram_con_loop:
    addi a0, s2, 0x400         # D-SRAM 0x0000_1400
    jal  ra, fn_sram_rmw_all
    andi t0, s10, 1
    beq  t0, zero, c0_dsram_con_next
    j    c0_dsram_con_next     # odd-cycle taken jump to shift I-Fetch alignment
c0_dsram_con_next:
    addi s10, s10, -1
    bne  s10, zero, c0_dsram_con_loop

    # 7g. Phase B: Signal Core 1 to hammer D-Bus continuously (c1_cmd = 1)
    addi t0, zero, 1
    sw   t0, 0x720(s2)
c0_wait_p2:
    lw   t0, 0x728(s2)
    beq  t0, zero, c0_wait_p2

    # Full 4 x 4 DMA matrix (4 inc_modes x {1, 4, 6, 16}) under 3-way contention!
    # CTRL write hits no_contend=0; Core 1 + Core 0 polling hits cpu_contend=1 & all3_req!
    la   s10, tbl_dma_ctrl     # 1, 3, 5, 7
    addi s11, zero, 4
dma_mode_loop:
    lbu  a4, 0(s10)
    la   a5, tbl_dma_len       # 1, 4, 6, 16
    addi a6, zero, 4
dma_len_loop:
    lbu  a7, 0(a5)
    li   t0, 0x00001500
    sw   t0, 8(s4)             # SRC
    li   t0, 0x00001600
    sw   t0, 12(s4)            # DST
    sw   a7, 16(s4)            # LEN_WORDS
    sw   a4, 0(s4)             # CTRL (start)
dma_con_wait:
    lw   t1, 4(s4)             # Core 0 hammers D-Bus simultaneously with Core 1 & DMA!
    andi t2, t1, 2
    beq  t2, zero, dma_con_wait
    addi a5, a5, 1
    addi a6, a6, -1
    bne  a6, zero, dma_len_loop
    addi s10, s10, 1
    addi s11, s11, -1
    bne  s11, zero, dma_mode_loop

    # 7h. Spinlock Held + DMA Active + Core 1 Hammering D-Bus
    #     Covers <m_dma, win_dma, locked>, acq_busy, write-1 to SPINLOCK, 3-way RR!
    lw   t0, 0x30(s1)          # Acquire SPINLOCK (returns 0)
    bne  t0, zero, test_fail
    lw   t0, 0x30(s1)          # Read while locked -> returns 1 (acq_busy)
    beq  t0, zero, test_fail

    li   t0, 0x00001500
    sw   t0, 8(s4)
    li   t0, 0x00001600
    sw   t0, 12(s4)
    addi t0, zero, 16
    sw   t0, 16(s4)
    addi t0, zero, 7
    sw   t0, 0(s4)             # Start 16-word DMA while SPINLOCK is LOCKED!
dma_locked_wait:
    lw   t1, 4(s4)
    sw   t1, 0x790(s2)         # Extra D-Bus write for dense 3-way contention
    andi t2, t1, 2
    beq  t2, zero, dma_locked_wait

    # Exercise write-1 to SPINLOCK branch, then release (write-0)
    addi t0, zero, 1
    sw   t0, 0x30(s1)
    sw   zero, 0x30(s1)        # Release SPINLOCK

    # 7i. Phase C: Park Core 1, test c1_rst_pulse (0x3) & c1_disabled (0x0)
    addi t0, zero, 2
    sw   t0, 0x720(s2)         # Tell Core 1 to exit D-Bus loop & park
c0_wait_c1_done:
    lw   t0, 0x72C(s2)
    beq  t0, zero, c0_wait_c1_done

    la   t0, c1_park_only
    sw   t0, 0x2C(s1)          # Safe park entry PC for reset pulse
    addi t0, zero, 3
    sw   t0, 0x28(s1)          # CORE1_CTRL = en=1 | rst_pulse=1 (c1_rst_pulse)
    nop
    nop
    nop
    nop
    sw   zero, 0x28(s1)        # CORE1_CTRL = en=0 (c1_disabled)
    lw   t1, 0x28(s1)
    andi t1, t1, 1
    bne  t1, zero, test_fail

# =============================================================================
# SECTION 8: Save Perf Counters, Signal Stage-1 Pass 0xA55A, Trigger WDT Reset
# =============================================================================
    lw   t0, 0x18(s1)          # MCYCLE_LO
    sw   t0, 0x300(s2)
    lw   t0, 0x1C(s1)          # MINSTRET_LO
    sw   t0, 0x304(s2)
    lw   t0, 0x3C(s1)          # MINSTRET1_LO
    sw   t0, 0x308(s2)

    li   t0, 0xFFFF
    sw   t0, 8(s0)             # GPIO_OE = 0xFFFF
    li   t0, 0xA55A
    sw   t0, 4(s0)             # GPIO_OUT = 0xA55A (Stage 1 Pass)

    addi t0, zero, 64
    sw   t0, 8(s1)             # WDT_LOAD = 64
    addi t0, zero, 1
    sw   t0, 4(s1)             # WDT_CTRL.en = 1
wait_wdt_rst:
    jal  zero, wait_wdt_rst

# =============================================================================
# POST-WATCHDOG REBOOT: Clear wdt_expired, verify Core 1 parked, signal 0xBEEF
# =============================================================================
post_wdt_reboot:
    li   t6, 0xDE18
    addi t0, zero, 2
    sw   t0, 4(s1)             # W1C wdt_expired (expired_w1c)
    lw   t1, 4(s1)
    andi t1, t1, 2
    bne  t1, zero, test_fail

    lw   t1, 0x28(s1)          # CORE1_CTRL.en must be 0
    andi t1, t1, 1
    bne  t1, zero, test_fail

    lw   t1, 0x20(s1)          # SOC_ID == 0x564D3102
    li   t2, 0x564D3102
    bne  t1, t2, test_fail

    # Drain UART RX if host sent a byte during Stage 2
    lw   t1, 8(s8)
    andi t1, t1, 2
    beq  t1, zero, stage2_done
    lw   t2, 4(s8)
stage2_done:
    li   t0, 0xFFFF
    sw   t0, 8(s0)
    li   t0, 0xBEEF
    sw   t0, 4(s0)             # GPIO_OUT = 0xBEEF (Stage 2 Pass)
halt_ok:
    jal  zero, halt_ok

# =============================================================================
# SUBROUTINES
# =============================================================================
fn_ret_ok:
    jalr zero, ra, 0

# fn_sram_rmw_all(a0 = word-aligned base address)
# Covers: word_wr, half_lo, half_hi, read_acc, byte_wr0..3
fn_sram_rmw_all:
    sw   zero, 0(a0)           # word_wr (4'b1111)
    li   t0, 0x3344
    sh   t0, 0(a0)             # half_lo (4'b0011)
    li   t0, 0x1122
    sh   t0, 2(a0)             # half_hi (4'b1100)
    lw   t1, 0(a0)             # read_acc
    li   t2, 0x11223344
    bne  t1, t2, test_fail
    addi t0, zero, 0xAA
    sb   t0, 0(a0)             # byte_wr0 (4'b0001)
    addi t0, zero, 0xBB
    sb   t0, 1(a0)             # byte_wr1 (4'b0010)
    addi t0, zero, 0xCC
    sb   t0, 2(a0)             # byte_wr2 (4'b0100)
    addi t0, zero, 0xDD
    sb   t0, 3(a0)             # byte_wr3 (4'b1000)
    lw   t1, 0(a0)             # read_acc
    li   t2, 0xDDCCBBAA
    bne  t1, t2, test_fail
    jalr zero, ra, 0

test_fail:
    li   t0, 0xFFFF
    sw   t0, 8(s0)
    sw   t6, 4(s0)
halt_fail:
    jal  zero, halt_fail

# =============================================================================
# CORE 1 WORKER ENTRY POINT (Hart 1)
# =============================================================================
core1_cov_entry:
    li   s1, 0x20000500        # SysCtrl
    li   s2, 0x00001000        # D-SRAM

    # Verify HART_ID == 1
    lw   t0, 0x24(s1)
    addi t1, zero, 1
    bne  t0, t1, c1_fail

    # Read MBOX_0TO1 (clears mbox_0to1_valid) & verify 0xCAFE1234
    lw   t0, 0x34(s1)
    li   t1, 0xCAFE1234
    bne  t0, t1, c1_fail

    # Full RV32I ALU, Shift, Branch & Sub-word Load/Store on Core 1 (boosts u_cpu1!)
    li   t0, 0xAAAA5555
    li   t1, 0x5555AAAA
    add  t2, t0, t1
    sub  t2, t1, t0
    xor  t2, t0, t1
    or   t2, t0, t1
    and  t2, t0, t1
    addi t3, zero, 4
    sll  t2, t1, t3
    srl  t2, t0, t3
    sra  t2, t0, t3
    slt  t2, t0, t1
    sltu t2, t0, t1
    slti  t2, t0, 0
    sltiu t2, t0, 1
    xori  t2, t1, -1
    ori   t2, t2, 0x33
    andi  t2, t2, 0x7F
    slli  t2, t2, 2
    srli  t2, t2, 1
    srai  t2, t0, 3
    auipc t2, 0

    # Core 1 all 6 branches (taken & not-taken)
    li   t0, -5
    li   t1, 3
    beq  t0, t1, c1_fail
    beq  t1, t1, c1_b1
    j    c1_fail
c1_b1:
    bne  t1, t1, c1_fail
    bne  t0, t1, c1_b2
    j    c1_fail
c1_b2:
    blt  t1, t0, c1_fail
    blt  t0, t1, c1_b3
    j    c1_fail
c1_b3:
    bge  t0, t1, c1_fail
    bge  t1, t0, c1_b4
    j    c1_fail
c1_b4:
    bltu t0, t1, c1_fail
    bltu t1, t0, c1_b5
    j    c1_fail
c1_b5:
    bgeu t1, t0, c1_fail
    bgeu t0, t1, c1_b6
    j    c1_fail
c1_b6:
    # Core 1 sub-word store/load on private D-SRAM slot 0x17A0
    sw   zero, 0x7A0(s2)
    li   t0, 0x3344
    sh   t0, 0x7A0(s2)
    addi t0, zero, 0xEE
    sb   t0, 0x7A2(s2)
    lb   t1, 0x7A0(s2)
    lbu  t1, 0x7A1(s2)
    lh   t1, 0x7A0(s2)
    lhu  t1, 0x7A2(s2)
    jal  ra, c1_sub_ret

    # Write MBOX_1TO0 = 0x55AA1234, then Core 1 reads MBOX_1TO0 (mbox10_rd_noclr!)
    li   t0, 0x55AA1234
    sw   t0, 0x38(s1)
    lw   t1, 0x38(s1)          # Core 1 reads MBOX_1TO0 -> valid stays 1!
    bne  t1, t0, c1_fail

    # Signal Phase A done -> enter pure I-Fetch spin loop (minimal D-Bus traffic)
    addi t0, zero, 1
    sw   t0, 0x724(s2)
c1_ifetch_spin:
    addi t3, zero, 12
c1_ifetch_burst:
    addi t3, t3, -1
    j    c1_ifetch_step        # odd-cycle jump alternates I-SRAM fetch phase
c1_ifetch_step:
    bne  t3, zero, c1_ifetch_burst
    lw   t0, 0x720(s2)         # Poll c1_cmd
    beq  t0, zero, c1_ifetch_spin

    # Phase B: Signal ready & hammer D-Bus continuously for 3-way contention!
    addi t0, zero, 1
    sw   t0, 0x728(s2)
    addi t4, zero, 1
c1_dbus_hammer:
    lw   t1, 0x780(s2)
    addi t1, t1, 1
    sw   t1, 0x780(s2)
    lw   t0, 0x720(s2)
    beq  t0, t4, c1_dbus_hammer

    # Phase C: Signal all done and park safely
    addi t0, zero, 1
    sw   t0, 0x72C(s2)
c1_park_only:
    jal  zero, c1_park_only

c1_sub_ret:
    jalr zero, ra, 0

c1_fail:
    li   t0, 0xDEADDEAD
    sw   t0, 0x38(s1)
    jal  zero, c1_park_only

# =============================================================================
# COMPACT READ-ONLY TABLES (must remain well below 0x0000_0900!)
# =============================================================================
tbl_npu_a:
    # Row 0: [-128, -10,   0,  10] -> 0x0A00F680
    # Row 1: [ 127,  50, -50, 127] -> 0x7FCE327F
    # Row 2: [ -64,   0,  64, -10] -> 0xF64000C0
    # Row 3: [   0, 127,-128,   0] -> 0x00807F00
    .word 0x0A00F680, 0x7FCE327F, 0xF64000C0, 0x00807F00

tbl_npu_b:
    # Diagonal [2, 1, 1, 2]
    .word 0x00000002, 0x00000100, 0x00010000, 0x02000000

tbl_npu_post:
    # {0x00, 0x20, 0x0D, 0x25}
    .word 0x250D2000

tbl_npu_ridx:
    # {0x00, 0x04, 0x08, 0x0C, 0x01, pad}
    .word 0x0C080400, 0x00000001

tbl_spi_div:
    # {0, 1, 2, 4}
    .word 0x04020100

tbl_spi_pat:
    # {0x00, 0xFF, 0xA5, 0x5A, 0x3C, pad}
    .word 0x5AA5FF00, 0x0000003C

tbl_dma_ctrl:
    # {0x01 (fixed_fixed), 0x03 (src_inc), 0x05 (dst_inc), 0x07 (both_inc)}
    .word 0x07050301

tbl_dma_len:
    # {1, 4, 6, 16}
    .word 0x10060401
