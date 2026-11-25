// =============================================================================
// Class       : uart_boot_seq
// Project     : Dual-Core RV32I SoC UVM Verification Environment
// Description : UVM sequences for UART Secure Bootloader protocol:
//                 - Optional pre-sync noise bytes (!= 0x7F)
//                 - Sync 0x7F -> 'y' (0x79)
//                 - Word count N + N little-endian 32-bit words -> ACK (0x06)
//                 - Valid CRC32 -> EOT (0x04) + BOOT_LOCK=1
//                 - 1-bit or multi-bit corrupt CRC32 -> NAK (0x15)
//                 - Supports hex file load (+ optional NOP padding) or mini-app
// =============================================================================
`ifndef UART_BOOT_SEQ_SV
`define UART_BOOT_SEQ_SV

class uart_boot_seq extends uvm_sequence #(uart_frame_item);
    `uvm_object_utils(uart_boot_seq)

    // Sequence configuration knobs
    string            app_hex_path;
    bit               use_hex_file;
    int unsigned      synthetic_len;      // used when use_hex_file == 0
    int unsigned      pad_nops;           // optional trailing RV32I NOPs (0x00000013)
    int unsigned      num_noise_bytes;    // non-0x7F bytes injected before Sync
    boot_crc_status_e crc_mode;
    int unsigned      resp_timeout_clks;

    // Handles wired by test before seq.start()
    uart_monitor                      mon_h;
    virtual soc_pin_if                pin_vif;
    virtual soc_tap_if                tap_vif;
    uvm_analysis_port #(boot_tx_item) boot_ap;

    // Results exposed back to caller
    logic [7:0]       final_resp;
    logic [31:0]      golden_crc;
    logic [31:0]      sent_crc;
    int unsigned      loaded_words;

    function new(string name = "uart_boot_seq");
        super.new(name);
        app_hex_path      = "../../firmware/apps/app_update.hex";
        use_hex_file      = 1'b1;
        synthetic_len     = 2;
        pad_nops          = 0;
        num_noise_bytes   = 0;
        crc_mode          = BOOT_CRC_PASS;
        resp_timeout_clks = 50000;
        final_resp        = 8'h00;
        golden_crc        = 32'd0;
        sent_crc          = 32'd0;
        loaded_words      = 0;
    endfunction

    protected virtual task send_byte(input logic [7:0] b, input bit noise = 1'b0);
        uart_frame_item req;
        req = uart_frame_item::type_id::create("uart_req");
        start_item(req);
        req.data           = b;
        req.post_stop_clks = 3;
        req.direction      = UART_DIR_HOST_TO_DUT;
        req.is_noise       = noise;
        finish_item(req);
    endtask

    protected virtual function void load_payload(ref logic [31:0] words[$]);
        int          fd;
        int          rc;
        logic [31:0] w;

        words.delete();
        if (use_hex_file) begin
            fd = $fopen(app_hex_path, "r");
            if (fd == 0) begin
                `uvm_fatal("UART_BOOT_SEQ", $sformatf("Cannot open app hex file: %s", app_hex_path))
            end
            while (!$feof(fd)) begin
                rc = $fscanf(fd, "%h\n", w);
                if (rc == 1) begin
                    words.push_back(w);
                end
            end
            $fclose(fd);

            // Optional NOP padding (harmless after inf_loop) to exercise large N bin
            for (int unsigned p = 0; p < pad_nops; p++) begin
                words.push_back(32'h0000_0013);
            end
        end else begin
            // Synthetic payload: valid RV32I NOPs + halt loop (jal zero, 0)
            int unsigned n_use;
            n_use = (synthetic_len < 1) ? 1 : (synthetic_len > 255 ? 255 : synthetic_len);
            for (int unsigned i = 0; i < n_use - 1; i++) begin
                words.push_back(32'h0000_0013); // addi x0, x0, 0 (NOP)
            end
            words.push_back(32'h0000_006F);     // jal zero, 0 (self-loop)
        end
    endfunction

    virtual task body();
        logic [31:0] words[$];
        logic [31:0] crc_acc;
        logic [7:0]  rx_b;
        bit          timed_out;
        int unsigned ack_cnt;
        int unsigned bit_pos;
        logic [7:0]  noise_b;
        boot_tx_item summary;

        if (mon_h == null || pin_vif == null || tap_vif == null) begin
            `uvm_fatal("UART_BOOT_SEQ", "mon_h, pin_vif, and tap_vif must be set before starting uart_boot_seq")
        end

        load_payload(words);
        loaded_words = words.size();
        if (loaded_words == 0 || loaded_words > 255) begin
            `uvm_fatal("UART_BOOT_SEQ", $sformatf("Invalid payload length N=%0d (must be 1..255)", loaded_words))
        end

        // Compute golden IEEE 802.3 CRC-32
        crc_acc = 32'hFFFF_FFFF;
        foreach (words[i]) begin
            crc_acc = soc_scoreboard::crc32_step_word_le(crc_acc, words[i]);
        end
        golden_crc = crc_acc ^ 32'hFFFF_FFFF;

        case (crc_mode)
            BOOT_CRC_PASS: begin
                sent_crc = golden_crc;
            end
            BOOT_CRC_CORRUPT_1BIT: begin
                bit_pos  = $urandom_range(0, 31);
                sent_crc = golden_crc ^ (32'h1 << bit_pos);
            end
            BOOT_CRC_CORRUPT_MULTI: begin
                sent_crc = golden_crc ^ 32'hA55A_0F0F;
            end
            default: begin
                sent_crc = golden_crc;
            end
        endcase

        mon_h.flush_dut_tx();

        // 1. Optional pre-sync noise bytes (!= 0x7F)
        for (int unsigned n = 0; n < num_noise_bytes; n++) begin
            int unsigned rnd_val;
            rnd_val = $urandom_range(0, 255);
            noise_b = rnd_val[7:0];
            if (noise_b == 8'h7F) noise_b = 8'h55;
            `uvm_info("UART_BOOT_SEQ", $sformatf("Injecting pre-sync noise byte #%0d: 0x%02x", n, noise_b), UVM_MEDIUM)
            send_byte(noise_b, 1'b1);

            if (boot_ap != null) begin
                summary = boot_tx_item::type_id::create("noise_summary");
                summary.sync_type       = BOOT_SYNC_NOISE;
                summary.word_len        = loaded_words;
                summary.crc_status      = BOOT_CRC_TIMEOUT;
                summary.boot_lock_after = tap_vif.boot_lock;
                boot_ap.write(summary);
            end
        end

        // 2. Send Sync byte 0x7F and expect 'y' (0x79)
        `uvm_info("UART_BOOT_SEQ", $sformatf("Starting UART boot: N=%0d mode=%s golden_crc=0x%08x sent_crc=0x%08x",
                  loaded_words, crc_mode.name(), golden_crc, sent_crc), UVM_LOW)
        send_byte(8'h7F, 1'b0);

        mon_h.wait_dut_tx_byte(rx_b, timed_out, resp_timeout_clks);
        if (timed_out || rx_b !== 8'h79) begin
            `uvm_error("UART_BOOT_SEQ", $sformatf("Sync handshake failed! timed_out=%0b rx=0x%02x (expected 0x79)",
                       timed_out, rx_b))
            return;
        end

        // 3. Send word count N
        send_byte(loaded_words[7:0], 1'b0);

        // 4. Stream N words (4 bytes LE each) and check ACK (0x06) per word
        ack_cnt = 0;
        for (int unsigned idx = 0; idx < loaded_words; idx++) begin
            logic [31:0] cur_w;
            cur_w = words[idx];
            send_byte(cur_w[7:0],   1'b0);
            send_byte(cur_w[15:8],  1'b0);
            send_byte(cur_w[23:16], 1'b0);
            send_byte(cur_w[31:24], 1'b0);

            mon_h.wait_dut_tx_byte(rx_b, timed_out, resp_timeout_clks);
            if (timed_out || rx_b !== 8'h06) begin
                `uvm_error("UART_BOOT_SEQ", $sformatf("Word #%0d ACK failed! timed_out=%0b rx=0x%02x (expected 0x06)",
                           idx, timed_out, rx_b))
                return;
            end
            ack_cnt++;
        end

        // 5. Stream 4-byte CRC32 (LE)
        send_byte(sent_crc[7:0],   1'b0);
        send_byte(sent_crc[15:8],  1'b0);
        send_byte(sent_crc[23:16], 1'b0);
        send_byte(sent_crc[31:24], 1'b0);

        // 6. Wait for EOT (0x04) or NAK (0x15)
        mon_h.wait_dut_tx_byte(final_resp, timed_out, resp_timeout_clks);
        if (timed_out) begin
            `uvm_error("UART_BOOT_SEQ", "Timed out waiting for EOT/NAK after CRC32!")
            return;
        end

        // Allow bootloader a few cycles to engage BOOT_LOCK after transmitting EOT
        pin_vif.wait_cycles(40);

        // Publish summary to scoreboard & coverage
        if (boot_ap != null) begin
            summary = boot_tx_item::type_id::create("boot_summary");
            summary.sync_type       = BOOT_SYNC_VALID;
            summary.word_len        = loaded_words;
            summary.crc_status      = crc_mode;
            summary.golden_crc      = golden_crc;
            summary.sent_crc        = sent_crc;
            summary.dut_final_resp  = final_resp;
            summary.ack_count       = ack_cnt;
            summary.boot_lock_after = tap_vif.boot_lock;
            boot_ap.write(summary);
        end
    endtask
endclass

`endif
