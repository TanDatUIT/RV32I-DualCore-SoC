#!/usr/bin/env bash
# Capture authentic screenshots from the local Arch Linux Kitty terminal
# executing real inspection commands against Final_Project_SoC_datdat logs.
set -euo pipefail

PROJ="/home/datdatarchlinux/Projects/1_Study/ChuyenDe_VM1/Final_Project_SoC_datdat"
DECK_ASSETS="$PROJ/presentation_deckcraft/assets"
TEX_ASSETS="$PROJ/latex_report/assets"

mkdir -p "$DECK_ASSETS" "$TEX_ASSETS"

ORIG_WID=$(niri msg -j focused-window | jq -r '.id // empty' 2>/dev/null || true)

capture_kitty() {
    local title="$1"
    local out_png="$2"
    local font_sz="$3"
    local win_w="$4"
    local win_h="$5"
    local cmd_script="$6"
    local tmp_sh="/tmp/kitty_cap_${RANDOM}.sh"

    cat > "$tmp_sh" <<EOF
#!/usr/bin/env bash
cd "$PROJ"
sleep 0.55
clear
$cmd_script
tput civis 2>/dev/null || true
sleep 60
EOF
    chmod +x "$tmp_sh"

    # Launch a genuine Kitty window with user's Kitty config (opaque for crisp slides/report)
    kitty \
        --title "$title" \
        -o background_opacity=1.0 \
        -o font_size="$font_sz" \
        -o window_padding_width=16 \
        -o confirm_os_window_close=0 \
        -o remember_window_size=no \
        bash "$tmp_sh" >/dev/null 2>&1 &
    local kpid=$!

    local wid=""
    for _ in $(seq 1 40); do
        wid=$(niri msg -j windows | jq -r --arg t "$title" '.[] | select(.title == $t) | .id' | head -n 1)
        if [[ -n "$wid" && "$wid" != "null" ]]; then
            break
        fi
        sleep 0.1
    done

    if [[ -z "$wid" || "$wid" == "null" ]]; then
        echo "[ERR] Could not find Niri window for: $title" >&2
        kill "$kpid" 2>/dev/null || true
        rm -f "$tmp_sh"
        return 1
    fi

    # Float and size the Kitty window cleanly before commands render (prevents line wrapping)
    niri msg action focus-window --id "$wid" >/dev/null 2>&1 || true
    niri msg action move-window-to-floating >/dev/null 2>&1 || true
    niri msg action set-window-width "$win_w" >/dev/null 2>&1 || true
    niri msg action set-window-height "$win_h" >/dev/null 2>&1 || true

    # Wait for script inside Kitty to clear and finish printing
    sleep 1.4

    # Capture exact Kitty window surface via Niri compositor
    niri msg action screenshot-window --id "$wid" --path "$out_png" >/dev/null
    sleep 0.2

    kill "$kpid" 2>/dev/null || true
    wait "$kpid" 2>/dev/null || true
    rm -f "$tmp_sh"

    # Auto-trim excess empty bottom space while preserving clean Kitty padding
    if [[ -f "$out_png" ]]; then
        /usr/bin/python3 - "$out_png" <<'PY'
import sys
from PIL import Image

p = sys.argv[1]
im = Image.open(p).convert("RGB")
w, h = im.size
px = im.load()
bg = px[w - 4, h - 4]

def diff(c1, c2):
    return abs(c1[0]-c2[0]) + abs(c1[1]-c2[1]) + abs(c1[2]-c2[2])

last_y = h - 1
for y in range(h - 1, 0, -1):
    row_has_fg = False
    for x in range(8, w - 8, 4):
        if diff(px[x, y], bg) > 18:
            row_has_fg = True
            break
    if row_has_fg:
        last_y = y
        break

crop_h = min(h, max(last_y + 34, int(w * 0.42)))
if crop_h < h - 30:
    im.crop((0, 0, w, crop_h)).save(p)
    h = crop_h
print(f"[+] Saved genuine Kitty capture: {p} ({w}x{h})")
PY
    fi
}

# ------------------------------------------------------------------------------
# 1. LaTeX Report + Slide 16: Xcelium RTL/GLS + Conformal LEC (server_logs_vm1.png)
# ------------------------------------------------------------------------------
capture_kitty \
    "kitty — Xcelium 24.03 RTL/GLS & Conformal LEC 24.10" \
    "$TEX_ASSETS/server_logs_vm1.png" \
    "11.0" "1480" "900" \
'
P="\033[1;36mdatdat@archlinux\033[0m:\033[1;34m~/Final_Project_SoC_datdat\033[0m\$"
echo -e "$P tail -n 7 reports/sim/tb_soc_full_rtl.log"
tail -n 7 reports/sim/tb_soc_full_rtl.log
echo ""
echo -e "$P tail -n 7 reports/sim/tb_soc_full_fp6_icg_pnr.log"
tail -n 7 reports/sim/tb_soc_full_fp6_icg_pnr.log
echo ""
echo -e "$P tail -n 7 reports/sim/tb_soc_bootloader_pnr.log"
tail -n 7 reports/sim/tb_soc_bootloader_pnr.log
echo ""
echo -e "$P sed -n \"156,161p;191p\" reports/lec/lec_rtl2fp6_icg.log"
sed -n "156,161p;191p" reports/lec/lec_rtl2fp6_icg.log
'

# ------------------------------------------------------------------------------
# 2. Slide 4: Project Directory Tree & Sign-off Outputs (vm1_workspace_tree.png)
# ------------------------------------------------------------------------------
capture_kitty \
    "kitty — Final_Project_SoC_datdat Workspace & Outputs" \
    "$DECK_ASSETS/vm1_workspace_tree.png" \
    "11.5" "1440" "820" \
'
P="\033[1;36mdatdat@archlinux\033[0m:\033[1;34m~/Final_Project_SoC_datdat\033[0m\$"
echo -e "$P uname -sr && ls -d rtl/ firmware/ sdc/ sim/ scripts/ uvm/ reports/ outputs/"
uname -sr
ls -CF -d rtl/ firmware/ sdc/ sim/ scripts/ uvm/ reports/ outputs/
echo ""
echo -e "$P ls rtl/rv32i rtl/bus rtl/mem rtl/accel rtl/dma rtl/periph"
ls rtl/rv32i rtl/bus rtl/mem rtl/accel rtl/dma rtl/periph
echo ""
echo -e "$P ls -lh outputs/soc_syn_icg.* outputs/soc_top.*"
ls -lh outputs/soc_syn_icg.v outputs/soc_syn_icg.sdc outputs/soc_top.gds outputs/soc_top.spef outputs/soc_top_final.def outputs/soc_top.sdf outputs/soc_top_final_pr.v outputs/soc_top_pnr_lec.v
'

# ------------------------------------------------------------------------------
# 3. Slide 13: QuestaSim UVM-1.1d 6/6 PASS & Coverage 92.57% (vm2_uvm_cov_logs.png)
# ------------------------------------------------------------------------------
capture_kitty \
    "kitty — QuestaSim UVM-1.1d Regression & vcover 92.57%" \
    "$DECK_ASSETS/vm2_uvm_cov_logs.png" \
    "11.0" "1480" "900" \
'
P="\033[1;36mdatdat@archlinux\033[0m:\033[1;34m~/Final_Project_SoC_datdat\033[0m\$"
echo -e "$P grep -hE \"UVM TEST PASSED\" uvm/sim/logs/*_cov_s*.log | sed \"s|.*\\[BASE_TEST\\] ||\""
grep -hE "UVM TEST PASSED" uvm/sim/logs/*_cov_s*.log | sed "s|.*\[BASE_TEST\] ||"
echo -e "$P grep -hE \"Total Mismatches\" uvm/sim/logs/*_cov_s*.log | sort -u | sed \"s|.*\\[SB\\] |\\[SB\\] |\""
grep -hE "Total Mismatches" uvm/sim/logs/*_cov_s*.log | sort -u | sed "s|.*\[SB\] |\[SB\] |"
echo ""
echo -e "$P cat uvm/sim/cov/cov_summary.rpt"
cat uvm/sim/cov/cov_summary.rpt
'

# ------------------------------------------------------------------------------
# 4. Slide 22: FP6_icg_u65 Genus ICG + Innovus Sign-off Logs (vm1_fp6_signoff_logs.png)
# ------------------------------------------------------------------------------
capture_kitty \
    "kitty — FP6_icg_u65 Genus ICG & Innovus Sign-off Logs" \
    "$DECK_ASSETS/vm1_fp6_signoff_logs.png" \
    "11.0" "1440" "860" \
'
P="\033[1;36mdatdat@archlinux\033[0m:\033[1;34m~/Final_Project_SoC_datdat\033[0m\$"
echo -e "$P grep -E \"Total Clock Gating|RC Gated Flip-flops|Avg Toggle\" reports/syn/run_100.0MHz_icg/clock_gating.rpt"
grep -E "Total Clock Gating|RC Gated Flip-flops|Avg Toggle" reports/syn/run_100.0MHz_icg/clock_gating.rpt
echo ""
echo -e "$P zcat reports/pnr/area_sweep/FP6_icg_u65/signoff/signoff_setup.summary.gz | sed -n \"12,21p;30,36p\""
zcat reports/pnr/area_sweep/FP6_icg_u65/signoff/signoff_setup.summary.gz | sed -n "12,21p;30,36p"
echo ""
echo -e "$P zcat reports/pnr/area_sweep/FP6_icg_u65/signoff/signoff_hold_hold.summary.gz | sed -n \"12,19p\""
zcat reports/pnr/area_sweep/FP6_icg_u65/signoff/signoff_hold_hold.summary.gz | sed -n "12,19p"
echo ""
echo -e "$P grep -hE \"No DRC|No Violations|no problems|Total (Internal|Switching|Leakage|Power):\" reports/pnr/area_sweep/FP6_icg_u65/route/{drc_fixed,antenna,connectivity}.rpt reports/pnr/area_sweep/FP6_icg_u65/signoff/power.rpt | head -n 8"
grep -hE "No DRC|No Violations|no problems|Total (Internal|Switching|Leakage|Power):" reports/pnr/area_sweep/FP6_icg_u65/route/drc_fixed.rpt reports/pnr/area_sweep/FP6_icg_u65/route/antenna.rpt reports/pnr/area_sweep/FP6_icg_u65/route/connectivity.rpt reports/pnr/area_sweep/FP6_icg_u65/signoff/power.rpt | head -n 8
'

# ------------------------------------------------------------------------------
# 5. Slide 32: Tempus 23.14 MMMC + Voltus 23.14 IR-Drop + DRV (vm1_tempus_voltus_drv_logs.png)
# ------------------------------------------------------------------------------
capture_kitty \
    "kitty — Tempus 23.14 MMMC, Voltus Static IR-Drop & DRV" \
    "$DECK_ASSETS/vm1_tempus_voltus_drv_logs.png" \
    "11.0" "1480" "860" \
'
P="\033[1;36mdatdat@archlinux\033[0m:\033[1;34m~/Final_Project_SoC_datdat\033[0m\$"
echo -e "$P grep -E \"REPORT ANALYSIS|-0\\.071|-0\\.016\" reports/pnr/area_sweep/FP6_icg_u65/tempus_nominal/tempus_summary.rpt"
grep -E "REPORT ANALYSIS|-0\.071|-0\.016" reports/pnr/area_sweep/FP6_icg_u65/tempus_nominal/tempus_summary.rpt
echo ""
echo -e "$P grep -E \"Power Net|Minimum, Average, Maximum (IR drop|Reff)|Number of Violations\" reports/pnr/voltus/fp6_icg_u65/rail/CORE_25C_avg_1/Reports/{VDD/VDD,VSS/VSS}.main.rpt"
grep -E "Power Net|Minimum, Average, Maximum (IR drop|Reff)|Number of Violations" reports/pnr/voltus/fp6_icg_u65/rail/CORE_25C_avg_1/Reports/VDD/VDD.main.rpt reports/pnr/voltus/fp6_icg_u65/rail/CORE_25C_avg_1/Reports/VSS/VSS.main.rpt | sed "s|reports/pnr/voltus/fp6_icg_u65/rail/CORE_25C_avg_1/Reports/||"
echo ""
echo -e "$P grep -A 8 \"Check type : max_transition\" reports/pnr/area_sweep/FP6_icg_u65/signoff/constraint_violators.rpt | head -n 10"
grep -A 8 "Check type : max_transition" reports/pnr/area_sweep/FP6_icg_u65/signoff/constraint_violators.rpt | head -n 10
'

# ------------------------------------------------------------------------------
# 6. Slide 35: Area-Power Sweep + FP6 Placement/CTS + SHA-256 (vm1_faraday_sha256_logs.png)
# ------------------------------------------------------------------------------
capture_kitty \
    "kitty — Area-Power Sweep, Placement/CTS & Deliverables" \
    "$DECK_ASSETS/vm1_faraday_sha256_logs.png" \
    "11.0" "1480" "860" \
'
P="\033[1;36mdatdat@archlinux\033[0m:\033[1;34m~/Final_Project_SoC_datdat\033[0m\$"
echo -e "$P for d in FP1_u50 FP2_u60 FP3_u70 FP4_u78 FP5_u85 FP6_icg_u65; do printf \"%-12s | \" \"\$d\"; zcat reports/pnr/area_sweep/\$d/signoff/signoff_setup.summary.gz | grep -E \"WNS|Density\" | tr \"\n\" \" \"; echo; done"
for d in FP1_u50 FP2_u60 FP3_u70 FP4_u78 FP5_u85 FP6_icg_u65; do
    printf "%-12s | " "$d"
    zcat "reports/pnr/area_sweep/$d/signoff/signoff_setup.summary.gz" | grep -E "WNS \(ns\)|Density:" | sed "s/|//g; s/  */ /g" | tr "\n" " "
    echo ""
done
echo ""
echo -e "$P grep -hE \"Placed|Unplaced|Overflow:|Placement Density\" reports/pnr/area_sweep/FP6_icg_u65/placement/{checkPlace,congestion}.rpt | head -n 6"
grep -hE "Placed|Unplaced|Overflow:|Placement Density" reports/pnr/area_sweep/FP6_icg_u65/placement/checkPlace.rpt reports/pnr/area_sweep/FP6_icg_u65/placement/congestion.rpt | head -n 6
echo ""
echo -e "$P grep -E \"Clock Tree|Buffers|Inverters|Clock Gates|Sinks\" reports/pnr/area_sweep/FP6_icg_u65/cts/clock_trees.rpt | head -n 6"
grep -E "Clock Tree|Buffers|Inverters|Clock Gates|Sinks" reports/pnr/area_sweep/FP6_icg_u65/cts/clock_trees.rpt | head -n 6
echo ""
echo -e "$P sha256sum outputs/soc_top.gds outputs/soc_top.spef outputs/soc_top_final_pr.v outputs/soc_top_pnr_lec.v"
sha256sum outputs/soc_top.gds outputs/soc_top.spef outputs/soc_top_final_pr.v outputs/soc_top_pnr_lec.v
'

# Restore original user window focus
if [[ -n "$ORIG_WID" ]]; then
    niri msg action focus-window --id "$ORIG_WID" >/dev/null 2>&1 || true
fi

echo "[+] All 6 genuine Kitty terminal screenshots captured cleanly!"
