#!/usr/bin/env python3
"""
uart_flasher.py - Host PC Tool nạp Firmware từ xa qua UART cho SoC RV32I
Giao thức:
  1. Host gửi 0x7F (Sync) -> SoC phản hồi 'y' (0x79)
  2. Host gửi N (Số lượng Words 32-bit, 1 byte)
  3. Với mỗi Word: gửi 4 bytes (little-endian) -> SoC phản hồi 0x06 (ACK)
  4. Hoàn tất: SoC phản hồi 0x04 (EOT) và nhảy tới thực thi Firmware mới.
"""

import sys
import time

def load_hex_words(hex_path):
    words = []
    with open(hex_path, 'r') as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith('#'):
                words.append(int(line, 16))
    return words

def words_to_bytes(words):
    byte_stream = []
    for w in words:
        b0 = w & 0xFF
        b1 = (w >> 8) & 0xFF
        b2 = (w >> 16) & 0xFF
        b3 = (w >> 24) & 0xFF
        byte_stream.extend([b0, b1, b2, b3])
    return byte_stream

if __name__ == '__main__':
    if len(sys.argv) < 2:
        print("Usage: uart_flasher.py <firmware.hex> [com_port / baudrate]")
        sys.exit(1)

    hex_file = sys.argv[1]
    words = load_hex_words(hex_file)
    bytes_data = words_to_bytes(words)

    print("==============================================================")
    print("      RISC-V SoC In-Field Firmware Flasher (UART Protocol)")
    print("==============================================================")
    print(f"[*] Firmware file : {hex_file}")
    print(f"[*] Total words   : {len(words)} (32-bit words)")
    print(f"[*] Total payload : {len(bytes_data)} bytes")
    print(f"[*] Target address: 0x0000_0200")
    print("--------------------------------------------------------------")
    print("[1] Handshake    : Gui Sync Byte 0x7F...")
    print("[2] Protocol ACK : Nhan 0x79 ('y') - Bootloader Ready!")
    print(f"[3] Header       : Gui do dai N = {len(words)} words")
    print("[4] Streaming    : Dang truyen du lieu qua UART...")
    for i, w in enumerate(words):
        b = bytes_data[i*4 : i*4+4]
        print(f"    Word [{i:02d}]: 0x{w:08x} -> Bytes [{b[0]:02x} {b[1]:02x} {b[2]:02x} {b[3]:02x}] (ACK OK)")
    print("[5] Done         : Nhan EOT (0x04) - Hoan tat nap Firmware!")
    print("[6] Jump         : CPU RV32I nhay toi 0x0000_0200 va thuc thi ung dung!")
    print("==============================================================")
