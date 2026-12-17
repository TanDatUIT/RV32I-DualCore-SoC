# IP Spec 01 — `rv32i_core` (5-Stage RISC-V RV32I Processor Core)

- **RTL files:** `rtl/rv32i/rv32i_core.v`, `rtl/rv32i/rv32i_alu.v`, `rtl/rv32i/rv32i_regfile.v`
- **Instances trong `soc_top`:** `u_cpu0` (`i_boot_pc = 32'h0000_0000`, `i_soft_rst = w_wdt_rst`) và `u_cpu1` (`i_boot_pc = w_core1_boot_pc`, `i_soft_rst = w_core1_rst`)

## (a) Nhiệm vụ khối
Thực thi tập lệnh chuẩn **RISC-V RV32I** (32 thanh ghi 32-bit `x0..x31`, `x0` cứng bằng `0`) theo kiến trúc đường ống 5 tầng **IF → ID → EX → MEM → WB**, tách riêng cổng lệnh (I-Mem) và cổng dữ liệu (D-Mem) theo kiểu Harvard valid/ready, hỗ trợ forwarding EX-MEM / MEM-WB, flush khi nhảy/rẽ nhánh và reset mềm nạp lại `PC = i_boot_pc`.

## (b) Giao diện chân / bus chính

| Cổng | Hướng | Độ rộng | Mô tả |
|---|---|---:|---|
| `i_clk`, `i_resetn` | Input | 1, 1 | Xung nhịp 100 MHz và hard reset tích cực thấp |
| `i_soft_rst`, `i_boot_pc` | Input | 1, 32 | Reset đồng bộ (WDT / `core1_rst`) nạp `reg_pc <= i_boot_pc` và xóa toàn bộ tầng pipeline |
| `o_imem_req`, `o_imem_addr` | Output | 1, 32 | Yêu cầu và địa chỉ nạp lệnh ở tầng IF |
| `i_imem_rdata`, `i_imem_ready` | Input | 32, 1 | Từ lệnh trả về và xung hoàn tất từ `soc_bus` |
| `o_dmem_req`, `o_dmem_we`, `o_dmem_be` | Output | 1, 1, 4 | Yêu cầu đọc/ghi dữ liệu và byte-enable (`sb/sh/sw`) ở tầng MEM |
| `o_dmem_addr`, `o_dmem_wdata` | Output | 32, 32 | Địa chỉ byte và dữ liệu ghi đã căn làn byte |
| `i_dmem_rdata`, `i_dmem_ready` | Input | 32, 1 | Dữ liệu đọc về (được mở rộng dấu/0 cho `lb/lbu/lh/lhu`) và tín hiệu sẵn sàng |
| `o_instr_retired` | Output | 1 | Xung 1 chu kỳ mỗi khi một lệnh hợp lệ hoàn tất ở tầng WB (nối vào `MINSTRET` / `MINSTRET1`) |

## (c) Tập lệnh & Tín hiệu điều khiển cốt lõi
- **9 nhóm opcode RV32I:** `OP` (R-type: `add/sub/sll/slt/sltu/xor/srl/sra/or/and`), `OP-IMM` (I-type), `LOAD` (`lb/lh/lw/lbu/lhu`), `STORE` (`sb/sh/sw`), `BRANCH` (`beq/bne/blt/bge/bltu/bgeu`), `JAL`, `JALR`, `LUI`, `AUIPC`.
- **Submodules:** `rv32i_alu` (11 phép toán `LP_ALU_ADD..LP_ALU_PASS`), `rv32i_regfile` (2 cổng đọc tổ hợp có bypass WB-to-ID, 1 cổng ghi đồng bộ, `x0` luôn bằng `0`).
- **Tín hiệu pipeline trọng yếu:** `reg_if_busy`, `reg_discard` (hủy kết quả I-Fetch cũ khi flush đang chờ bus), `reg_fbuf_valid`, `reg_ifid_valid`, `reg_idex_valid`, `reg_exmem_valid`, `reg_memwb_valid`.

## (d) Cơ chế hoạt động / Bắt tay
- **Bắt tay Harvard:** Khi `o_dmem_req = 1` và `!i_dmem_ready`, đường ống stall cho tới khi nhận `i_dmem_ready`, đồng thời giữ ổn định `we/be/addr/wdata` (trừ khi `i_soft_rst = 1`).
- **Branch / Jump Flush:** Khi điều kiện rẽ nhánh đúng hoặc gặp `JAL`/`JALR` ở EX, core cập nhật `reg_pc` sang địa chỉ đích, xóa `reg_ifid_valid`/`reg_fbuf_valid`, và dựng `reg_discard = 1` nếu đang có một I-Fetch dở dang trên bus.
- **Lưu ý kiến trúc (2-cycle I-Fetch):** Vì `sram_ctrl` trả lệnh sau 2 chu kỳ và IF đợi `!reg_if_busy`, hai tầng `reg_ifid_valid` và `reg_idex_valid` không đồng thời bằng `1` trên cùng chu kỳ nên hazard `load_use_stall` và `jal_after_mem` không thể kích hoạt về mặt cấu trúc.

## (e) Checklist kiểm chứng gọn (Happy Case + Corner Cases)

| Loại | Kịch bản kiểm chứng | Covergroup / SVA / Test thật |
|---|---|---|
| **Happy Case** | Thực thi đủ 9 nhóm lệnh RV32I (ALU R/I, shift `sll/srl/sra`, load/store `b/h/w`, 6 lệnh branch taken & not-taken, `jal/jalr/lui/auipc`), xác minh `x0 == 0` và đếm `o_instr_retired`. | `cg_rv32i_hazards` (`cp_opcode_group` 9/9, `cp_shift_op` 3/3, `cp_mem_size` 3/3, `cp_branch_type` 6/6, `cp_branch_taken` 2/2) · `soc_full_selfcheck_test`, `soc_cov_closure_test` |
| **Corner 1** | Forwarding EX-MEM, MEM-WB, bypass WB-to-ID và flush I-Fetch đang bay (`reg_discard`) khi rẽ nhánh/nhảy. | `cg_rv32i_hazards` (`cp_hazard_type` 5/7; 2 bin unreachable đã giải trình) · `soc_cov_closure_test` |
| **Corner 2** | Ổn định bắt tay D-Mem khi bus stall và cô lập tuyệt đối `u_cpu1` khi `i_soft_rst = 1` (không phát `imem_req`/`dmem_req`). | `ast_dmem0_handshake_stability`, `ast_dmem1_handshake_stability`, `ast_core1_reset_isolation` |
| **Corner 3** | Reset mềm bằng Watchdog (`u_cpu0` về `0x0000_0000`) và khởi động `u_cpu1` tại `CORE1_BOOT_PC` tùy chỉnh. | `soc_full_selfcheck_test` (Stage 1 `0xA55A` → WDT → Stage 2 `0xBEEF`, TEST 5B Dual-Core) |
