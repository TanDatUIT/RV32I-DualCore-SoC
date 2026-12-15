#!/usr/bin/env python3
"""
Build VM1_SoC_RV32I_Report_Deck.pptx (16:9 widescreen, 36 slides)
Báo cáo Đồ án Cuối khóa CE434.R11 — Chuyên đề Thiết kế Vi mạch 1 (Physical Design)
Đồng bộ 100% với báo cáo LaTeX & chuẩn hệ thống bài Lab VM1 (Lab 01 -> Lab 07):
  - Môi trường server vm1/vm2 & cây thư mục làm bài
  - Kiến trúc SoC, Luồng vận hành (Runtime), Mini-NPU 4x4, Khả năng Update (OTA + NPU), Bonus Proof Matrix
  - Môi trường DV (UVM-1.1d + SVA) & Đóng độ phủ 70,01% -> 92,57% (6/6 PASS)
  - Tổng hợp Genus ICG, PnR 2-Corner MMMC, Bảng tiến độ Pre-CTS -> Post-CTS -> ECO -> Signoff (Lab 04/05)
  - Chuỗi ảnh Innovus FP6 kèm chú thích màu sắc từng khối (xác thực từ DEF) & từng lớp kim loại (M1..M8)
  - Khảo sát Faraday 7 điểm, So sánh Density Wall (FP4 vs FP6), Tổng hợp 3 trụ cột PPA
  - Cadence Voltus 23.14 Static IR-Drop & RLRP (techonly.cl từ qrcTechFile) + 3 bản đồ nhiệt thật
  - Tempus 23.14 2-View MMMC, Bảng kiểm duyệt 10 Tiêu Chí Vàng Signoff Tapeout (Lab 06),
    Bảng tổng hợp đối chứng file log & SHA-256 gói bàn giao, Tổng kết & Hậu kiểm 2 vòng.
"""

from __future__ import annotations

from pathlib import Path
from PIL import Image
from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import MSO_ANCHOR, PP_ALIGN
from pptx.util import Inches, Pt

BASE_DIR = Path(__file__).resolve().parent
PROJECT_DIR = BASE_DIR.parent
LATEX_ASSETS_DIR = PROJECT_DIR / "latex_report" / "assets"
LOCAL_ASSETS_DIR = BASE_DIR / "assets"
TEMPLATE_PPTX = BASE_DIR / "templates" / "pptx_nova_blue-research.pptx"
OUTPUT_PPTX = BASE_DIR / "VM1_SoC_RV32I_Report_Deck.pptx"
UIT_LOGO = LATEX_ASSETS_DIR / "uit_logo_cover.png"

# Calm `pptx-nova` (`blue-research`) palette
WHITE = RGBColor(255, 255, 255)
BLUE_NAVY = RGBColor(0, 41, 95)        # #00295F Primary headings
BLUE_ACCENT = RGBColor(0, 100, 188)    # #0064BC Secondary accent
BLUE_SOFT = RGBColor(238, 245, 252)    # #EEF5FC Subtle highlight
GREEN_SOFT = RGBColor(236, 253, 245)   # #ECFDF5 Subtle pass row
GREEN_TEXT = RGBColor(22, 101, 52)     # #166534 Pass accent
AMBER_SOFT = RGBColor(255, 251, 235)   # #FFFBEB Subtle highlight
AMBER_TEXT = RGBColor(146, 64, 14)     # #92400E Amber text
RED_SOFT = RGBColor(254, 242, 242)     # #FEF2F2 Subtle fail row
RED_TEXT = RGBColor(153, 27, 27)       # #991B1B Fail accent
ROW_ALT = RGBColor(248, 250, 252)      # #F8FAFC Subtle table zebra
RULE_LIGHT = RGBColor(218, 223, 229)   # #DADFE5 Thin subtle rule
BOX_FILL = RGBColor(246, 249, 252)     # #F6F9FC Diagram block fill
TEXT_MAIN = RGBColor(30, 41, 59)       # #1E293B Main body text
TEXT_MUTED = RGBColor(100, 116, 139)   # #64748B Footnote & footer text

# Swatch colors matching Innovus GUI screenshots
SW_CYAN = RGBColor(0, 210, 230)
SW_YELLOW = RGBColor(230, 200, 0)
SW_GREEN = RGBColor(20, 145, 35)
SW_RED = RGBColor(225, 25, 25)
SW_MAGENTA = RGBColor(215, 35, 195)
SW_ORANGE = RGBColor(235, 135, 15)
SW_BLUE = RGBColor(35, 70, 210)
SW_PINK_MACRO = RGBColor(185, 105, 115)
SW_BROWN = RGBColor(145, 75, 45)

FONT_MAIN = "Be Vietnam Pro"
SLIDE_W = 13.333
SLIDE_H = 7.5
MX = 0.65
CW = SLIDE_W - 2 * MX
TOTAL_SLIDES = 36


def resolve_asset(name: str) -> Path:
    for d in (LOCAL_ASSETS_DIR, LATEX_ASSETS_DIR):
        p = d / name
        if p.exists():
            return p
    raise FileNotFoundError(f"Asset not found: {name}")


def load_base() -> Presentation:
    if not TEMPLATE_PPTX.exists():
        raise FileNotFoundError(f"Missing template: {TEMPLATE_PPTX}")
    prs = Presentation(str(TEMPLATE_PPTX))
    sldIdLst = prs.slides._sldIdLst
    for sldId in list(sldIdLst):
        prs.part.drop_rel(sldId.rId)
        sldIdLst.remove(sldId)
    return prs


def set_bg(slide, color: RGBColor = WHITE):
    fill = slide.background.fill
    fill.solid()
    fill.fore_color.rgb = color


def set_notes(slide, text: str):
    slide.notes_slide.notes_text_frame.text = text.strip()


def add_rule(slide, left: float, top: float, width: float, height: float, color: RGBColor = RULE_LIGHT):
    shp = slide.shapes.add_shape(
        MSO_SHAPE.RECTANGLE, Inches(left), Inches(top), Inches(width), Inches(height)
    )
    shp.fill.solid()
    shp.fill.fore_color.rgb = color
    shp.line.fill.background()
    shp.shadow.inherit = False
    return shp


def add_arrow_down(slide, cx: float, top: float, height: float = 0.22, color: RGBColor = BLUE_ACCENT):
    shp = slide.shapes.add_shape(
        MSO_SHAPE.DOWN_ARROW, Inches(cx - 0.08), Inches(top), Inches(0.16), Inches(height)
    )
    shp.fill.solid()
    shp.fill.fore_color.rgb = color
    shp.line.fill.background()
    shp.shadow.inherit = False
    return shp


def add_arrow_right(slide, left: float, cy: float, width: float = 0.24, color: RGBColor = BLUE_ACCENT):
    shp = slide.shapes.add_shape(
        MSO_SHAPE.RIGHT_ARROW, Inches(left), Inches(cy - 0.08), Inches(width), Inches(0.16)
    )
    shp.fill.solid()
    shp.fill.fore_color.rgb = color
    shp.line.fill.background()
    shp.shadow.inherit = False
    return shp


def add_text(
    slide,
    left: float,
    top: float,
    width: float,
    height: float,
    text: str,
    size: float = 13.5,
    bold: bool = False,
    italic: bool = False,
    color: RGBColor = TEXT_MAIN,
    align=PP_ALIGN.LEFT,
    valign=MSO_ANCHOR.TOP,
    line_spacing: float = 1.2,
):
    tb = slide.shapes.add_textbox(Inches(left), Inches(top), Inches(width), Inches(height))
    tf = tb.text_frame
    tf.word_wrap = True
    tf.vertical_anchor = valign
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    p = tf.paragraphs[0]
    p.alignment = align
    p.line_spacing = line_spacing
    r = p.add_run()
    r.text = text
    r.font.name = FONT_MAIN
    r.font.size = Pt(size)
    r.font.bold = bold
    r.font.italic = italic
    r.font.color.rgb = color
    return tb


def add_title_and_footer(slide, slide_num: int, title: str):
    set_bg(slide, WHITE)
    add_text(slide, MX, 0.38, CW, 0.48, title, size=20.6, bold=True, color=BLUE_NAVY, line_spacing=1.1)
    add_rule(slide, MX, 0.92, 1.15, 0.035, BLUE_ACCENT)

    add_rule(slide, MX, 6.96, CW, 0.008, RULE_LIGHT)
    add_text(
        slide,
        MX,
        7.05,
        9.2,
        0.28,
        "CE434.R11 (Chuyên đề VM1) — Nhóm PDK | Dual-Core RV32I SoC GPDK 45nm",
        size=9.0,
        color=TEXT_MUTED,
    )
    add_text(
        slide,
        10.8,
        7.05,
        SLIDE_W - MX - 10.8,
        0.28,
        f"{slide_num} / {TOTAL_SLIDES}",
        size=9.0,
        color=TEXT_MUTED,
        align=PP_ALIGN.RIGHT,
    )


def add_bullets(
    slide,
    left: float,
    top: float,
    width: float,
    height: float,
    items: list[tuple[str, str]],
    size: float = 13.0,
    space_after: float = 8.5,
    line_spacing: float = 1.2,
    bullet_char: str = "• ",
):
    tb = slide.shapes.add_textbox(Inches(left), Inches(top), Inches(width), Inches(height))
    tf = tb.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0

    for idx, (lead, body) in enumerate(items):
        p = tf.paragraphs[0] if idx == 0 else tf.add_paragraph()
        p.space_after = Pt(space_after)
        p.line_spacing = line_spacing

        if bullet_char:
            rb = p.add_run()
            rb.text = bullet_char
            rb.font.name = FONT_MAIN
            rb.font.size = Pt(size)
            rb.font.bold = True
            rb.font.color.rgb = BLUE_ACCENT

        if lead:
            rl = p.add_run()
            rl.text = lead
            rl.font.name = FONT_MAIN
            rl.font.size = Pt(size)
            rl.font.bold = True
            rl.font.color.rgb = BLUE_NAVY

        if body:
            rt = p.add_run()
            rt.text = body
            rt.font.name = FONT_MAIN
            rt.font.size = Pt(size)
            rt.font.color.rgb = TEXT_MAIN
    return tb


def add_picture_fit(
    slide,
    img_path: Path,
    left: float,
    top: float,
    width: float,
    height: float,
    border: bool = True,
):
    if not img_path.exists():
        raise FileNotFoundError(f"Missing image: {img_path}")
    with Image.open(img_path) as im:
        iw, ih = im.size
    img_r = iw / ih
    box_r = width / height
    if img_r >= box_r:
        pw = width
        ph = width / img_r
    else:
        ph = height
        pw = height * img_r
    pl = left + (width - pw) / 2.0
    pt = top + (height - ph) / 2.0
    pic = slide.shapes.add_picture(str(img_path), Inches(pl), Inches(pt), width=Inches(pw), height=Inches(ph))
    if border:
        pic.line.color.rgb = RULE_LIGHT
        pic.line.width = Pt(0.75)
    return (pl, pt, pw, ph)


def add_color_legend_row(
    slide,
    left: float,
    top: float,
    width: float,
    entries: list[tuple[RGBColor, str]],
    font_size: float = 8.6,
):
    """Draw a horizontal row of crisp color swatches + labels."""
    n = len(entries)
    step = width / n
    for i, (swatch_col, label) in enumerate(entries):
        x = left + i * step
        sw = slide.shapes.add_shape(MSO_SHAPE.RECTANGLE, Inches(x), Inches(top + 0.03), Inches(0.16), Inches(0.16))
        sw.fill.solid()
        sw.fill.fore_color.rgb = swatch_col
        sw.line.color.rgb = TEXT_MUTED
        sw.line.width = Pt(0.5)
        sw.shadow.inherit = False
        add_text(slide, x + 0.21, top, step - 0.24, 0.24, label, size=font_size, bold=True, color=TEXT_MAIN, line_spacing=1.05)


def style_cell(
    cell,
    text: str,
    size: float = 10.0,
    bold: bool = False,
    color: RGBColor = TEXT_MAIN,
    bg: RGBColor | None = None,
    align=PP_ALIGN.LEFT,
):
    if bg is not None:
        cell.fill.solid()
        cell.fill.fore_color.rgb = bg
    cell.vertical_anchor = MSO_ANCHOR.MIDDLE
    cell.margin_left = Inches(0.08)
    cell.margin_right = Inches(0.08)
    cell.margin_top = Inches(0.04)
    cell.margin_bottom = Inches(0.04)
    tf = cell.text_frame
    tf.word_wrap = True
    p = tf.paragraphs[0]
    p.alignment = align
    p.line_spacing = 1.13
    r = p.add_run()
    r.text = text
    r.font.name = FONT_MAIN
    r.font.size = Pt(size)
    r.font.bold = bold
    r.font.color.rgb = color


def add_block(
    slide,
    left: float,
    top: float,
    width: float,
    height: float,
    title: str,
    sub: str = "",
    fill_color: RGBColor = BOX_FILL,
    border_color: RGBColor = BLUE_NAVY,
    title_color: RGBColor = BLUE_NAVY,
    title_size: float = 10.5,
    sub_size: float = 8.8,
):
    shp = slide.shapes.add_shape(
        MSO_SHAPE.ROUNDED_RECTANGLE, Inches(left), Inches(top), Inches(width), Inches(height)
    )
    shp.adjustments[0] = 0.08
    shp.fill.solid()
    shp.fill.fore_color.rgb = fill_color
    shp.line.color.rgb = border_color
    shp.line.width = Pt(1.1)
    shp.shadow.inherit = False

    tf = shp.text_frame
    tf.word_wrap = True
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    tf.margin_left = tf.margin_right = Inches(0.05)
    tf.margin_top = tf.margin_bottom = Inches(0.03)
    p = tf.paragraphs[0]
    p.alignment = PP_ALIGN.CENTER
    p.line_spacing = 1.12
    r1 = p.add_run()
    r1.text = title
    r1.font.name = FONT_MAIN
    r1.font.size = Pt(title_size)
    r1.font.bold = True
    r1.font.color.rgb = title_color
    if sub:
        p2 = tf.add_paragraph()
        p2.alignment = PP_ALIGN.CENTER
        p2.line_spacing = 1.12
        r2 = p2.add_run()
        r2.text = sub
        r2.font.name = FONT_MAIN
        r2.font.size = Pt(sub_size)
        r2.font.color.rgb = TEXT_MAIN
    return shp


def add_table_data(
    slide,
    left: float,
    top: float,
    width: float,
    height: float,
    col_widths: list[float],
    headers: list[str],
    rows: list[list[str]],
    header_size: float = 10.0,
    body_size: float = 9.5,
    alignments: list | None = None,
    row_bg_fn=None,
):
    tbl_shape = slide.shapes.add_table(
        len(rows) + 1, len(headers), Inches(left), Inches(top), Inches(width), Inches(height)
    )
    tbl = tbl_shape.table
    for ci, w in enumerate(col_widths):
        tbl.columns[ci].width = Inches(w)

    for ci, h in enumerate(headers):
        al = alignments[ci] if alignments else PP_ALIGN.LEFT
        style_cell(tbl.cell(0, ci), h, size=header_size, bold=True, color=WHITE, bg=BLUE_NAVY, align=al)

    for ri, row in enumerate(rows):
        default_bg = WHITE if ri % 2 == 0 else ROW_ALT
        bg = row_bg_fn(ri, row) if row_bg_fn else default_bg
        for ci, val in enumerate(row):
            al = alignments[ci] if alignments else PP_ALIGN.LEFT
            bold = (ci == 0) or (bg in (GREEN_SOFT, RED_SOFT))
            col = TEXT_MAIN
            if bg == GREEN_SOFT and ci in (0, len(row) - 1):
                col = GREEN_TEXT
            elif bg == RED_SOFT and ci in (0, len(row) - 1):
                col = RED_TEXT
            elif bg == AMBER_SOFT and ci == len(row) - 1:
                col = AMBER_TEXT
            style_cell(tbl.cell(ri + 1, ci), val, size=body_size, bold=bold, color=col, bg=bg, align=al)
    return tbl_shape


def build_single_image_slide(
    prs: Presentation,
    slide_num: int,
    title: str,
    img_name: str,
    caption_lead: str,
    caption_body: str,
    notes: str,
):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, slide_num, title)
    add_picture_fit(slide, resolve_asset(img_name), MX, 1.12, CW, 5.15, border=True)
    add_bullets(
        slide, MX, 6.36, CW, 0.54,
        [(caption_lead, caption_body)],
        size=10.8, space_after=0.0, line_spacing=1.15,
    )
    set_notes(slide, notes)


# =============================================================================
# 36 SLIDES
# =============================================================================
def build_slide_01_cover(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    set_bg(slide, WHITE)
    add_rule(slide, 0, 0, SLIDE_W, 0.08, BLUE_NAVY)

    tx_x = MX
    if UIT_LOGO.exists():
        with Image.open(UIT_LOGO) as im:
            lw, lh = im.size
        sc = min(0.86 / lw, 0.86 / lh)
        slide.shapes.add_picture(
            str(UIT_LOGO), Inches(MX), Inches(0.42), width=Inches(lw * sc), height=Inches(lh * sc)
        )
        tx_x = MX + lw * sc + 0.24

    add_text(slide, tx_x, 0.45, 10.2, 0.30, "ĐẠI HỌC QUỐC GIA TP. HỒ CHÍ MINH", size=11.0, bold=True, color=TEXT_MUTED)
    add_text(
        slide, tx_x, 0.75, 10.2, 0.32,
        "TRƯỜNG ĐẠI HỌC CÔNG NGHỆ THÔNG TIN  —  KHOA KỸ THUẬT MÁY TÍNH",
        size=12.0, bold=True, color=BLUE_NAVY,
    )
    add_rule(slide, MX, 1.44, CW, 0.012, RULE_LIGHT)

    add_text(
        slide, MX, 1.72, CW, 0.34,
        "BÁO CÁO ĐỒ ÁN CUỐI KHÓA — CE434.R11 (CHUYÊN ĐỀ THIẾT KẾ VI MẠCH 1)",
        size=12.5, bold=True, color=BLUE_ACCENT,
    )
    add_text(
        slide, MX, 2.15, CW, 1.15,
        "Thiết kế, Kiểm chứng và Tối ưu hóa PPA Vật lý\nHệ thống SoC Dual-Core RISC-V RV32I trên tiến trình GPDK 45nm",
        size=24.0, bold=True, color=BLUE_NAVY, line_spacing=1.18,
    )
    add_text(
        slide, MX, 3.42, CW, 0.55,
        "RTL-to-GDSII Design, Verification, and PPA Optimization of a Dual-Core RV32I SoC in Cadence GPDK 45nm",
        size=13.0, italic=True, color=TEXT_MUTED,
    )
    add_rule(slide, MX, 4.10, 2.0, 0.035, BLUE_ACCENT)

    add_text(slide, MX, 4.34, 6.2, 0.32, "Giảng viên hướng dẫn:  ThS. Tạ Trí Đức", size=13.0, bold=True, color=BLUE_NAVY)
    add_text(slide, MX, 4.70, 6.2, 0.30, "Nhóm thực hiện:  Nhóm PDK", size=13.0, bold=True, color=TEXT_MAIN)

    members = [
        ["1", "Phạm Hoàng Hùng", "23520574"],
        ["2", "Bùi Tấn Đạt", "23520244"],
        ["3", "Đinh Khánh Đăng", "23520224"],
        ["4", "Phạm Chí Đạt", "23520265"],
    ]
    add_table_data(
        slide, 6.95, 4.30, 5.73, 1.92,
        [0.65, 3.38, 1.70],
        ["STT", "Sinh viên thực hiện", "MSSV"],
        members,
        header_size=9.5, body_size=9.5,
        alignments=[PP_ALIGN.CENTER, PP_ALIGN.LEFT, PP_ALIGN.CENTER],
    )
    add_text(slide, MX, 6.65, 6.0, 0.30, "TP. Hồ Chí Minh, Tháng 11/2026", size=11.5, bold=True, color=BLUE_NAVY)
    set_notes(slide, "Trang bìa báo cáo đồ án cuối khóa CE434.R11 — Nhóm PDK, GVHD ThS. Tạ Trí Đức.")


def build_slide_02_agenda(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 2, "Nội dung Trình bày")

    sections = [
        ("01", "Tổng quan, Môi trường Server & Cây thư mục Làm bài", "Đối chiếu yêu cầu CE434.R11 và hạ tầng thực nghiệm thực tế trên server asiclab (vm1/vm2)."),
        ("02", "Kiến trúc SoC, Luồng chạy, Mini-NPU, Tính Update & Chứng minh Bonus", "16 RTL, luồng Boot/SMP, giải phẫu Mini-NPU 4×4, cập nhật OTA/trọng số và ma trận chứng minh 6 gói điểm cộng."),
        ("03", "Kiểm chứng DV (UVM-1.1d + SVA), LEC 3/3 & Post-PnR GLS", "4 Agents Black/White-box, 5 Ref Models, 11 SVA, đóng độ phủ 70,01% → 92,57% (6/6 PASS), SimVision & log server."),
        ("04", "Tổng hợp Genus, PnR 2-Corner MMMC, Chuỗi Bảng Lab & Ảnh GUI FP6", "ICG (-70,02%), tiến độ Pre-CTS→Signoff, chuỗi ảnh GUI kèm bảng chú thích màu khối/lớp kim loại."),
        ("05", "Faraday PPA, Voltus IR-Drop, Tempus, Checklist 10 Tiêu chí Vàng & Đối chứng Log", "7 điểm PPA, so sánh Density Wall, 3 bản đồ nhiệt Voltus IR-Drop/RLRP, Checklist Tapeout chuẩn Lab 06 & SHA-256."),
    ]
    y = 1.32
    for num, head, desc in sections:
        add_text(slide, MX, y, 0.70, 0.50, num, size=19.0, bold=True, color=BLUE_ACCENT)
        add_text(slide, MX + 0.78, y, CW - 0.78, 0.32, head, size=13.8, bold=True, color=BLUE_NAVY)
        add_text(slide, MX + 0.78, y + 0.33, CW - 0.78, 0.34, desc, size=11.0, color=TEXT_MAIN)
        add_rule(slide, MX, y + 0.78, CW, 0.008, RULE_LIGHT)
        y += 1.02
    set_notes(slide, "Mục lục 5 phần đồng bộ đầy đủ với chuỗi bài Lab VM1, Voltus IR Drop và báo cáo LaTeX.")


def build_slide_03_requirements(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 3, "Mục tiêu Đề tài & Đối chiếu Yêu cầu CE434.R11")

    rows = [
        ["Lõi xử lý CPU", "Single-Core RV32I (1 Master)", "Dual-Core SMP RV32I (u_cpu0, u_cpu1 5 tầng, Shared Adder + Unified Barrel Shifter -27,7% cell)"],
        ["Bộ nhớ SRAM", "1× Hard Macro sram_2k_macro (4 KB)", "2× Hard Macro sram_2k_macro (8 KB Harvard: Shared I-SRAM + D-SRAM, Multi-Macro Floorplan)"],
        ["Khối tăng tốc", "≥ 1 Accelerator có Wrapper bus", "Systolic Array 4×4 Mini-NPU (kế thừa Lab 01/06 + Diagonal Skewing + Post-Proc) + Simple DMA"],
        ["Ngoại vi & Bảo mật", "3 ngoại vi: Timer, UART, GPIO", "Timer, UART 8N1, GPIO 16-bit + HW CRC-32 IEEE 802.3, SPI Master 4-mode, Watchdog, SysCtrl SMP, OTA Bootloader"],
        ["Công nghệ & Tần số", "GPDK 45nm, mục tiêu f ≥ 50 MHz", "GPDK 45nm @ 100 MHz (2× chuẩn), MMMC 2 góc thật: Slow 0,9V/125°C (Setup) & Fast 1,1V/0°C (Hold)"],
        ["Kiểm chứng & Sign-off", "Synthesis, PnR, STA cơ bản", "UVM 92,57% + SVA 11/11, LEC 3/3, GLS 3/3, Genus ICG, Faraday 7 điểm, Tempus MMMC & Voltus IR-Drop"],
    ]
    add_table_data(
        slide, MX, 1.15, CW, 5.45,
        [2.05, 3.15, CW - 5.20],
        ["Hạng mục", "Yêu cầu tối thiểu (CE434.R11)", "Hiện thực mở rộng của Nhóm PDK"],
        rows,
        header_size=10.5, body_size=10.0,
    )
    set_notes(slide, "Bảng đối chiếu yêu cầu tối thiểu CE434.R11 và phạm vi mở rộng kế thừa toàn bộ chuỗi Lab VM1.")


def build_slide_04_vm1_workspace(prs: Presentation):
    build_single_image_slide(
        prs, 4,
        "Môi trường Thực nghiệm & Cây Thư mục Làm bài trên Server vm1",
        "vm1_workspace_tree.png",
        "Chạy thực tế trên cụm server lab (asiclab — Xeon Platinum 8260, 70 CPUs): ",
        "Tổ chức mạch lạc RTL/Firmware/Scripts/UVM/Reports/Outputs; bản chốt FP6_icg_u65 xuất đủ 107 MB deliverables (GDSII 30M, SPEF 34M, DEF 25M, SDF 13M, Netlist).",
        "Bằng chứng thực tế cây thư mục dự án và tệp kết quả trên server vm1.",
    )


def build_slide_05_architecture(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 5, "Kiến trúc Tổng thể Hệ thống SoC Dual-Core (soc_top)")

    add_block(slide, 0.65, 1.20, 2.05, 0.85, "CPU0 (Hart 0)", "RV32I 5-Stage\nBoot 0x0000_0000")
    add_block(slide, 2.90, 1.20, 2.05, 0.85, "CPU1 (Hart 1)", "RV32I 5-Stage\nCORE1_BOOT_PC")
    add_block(slide, 5.15, 1.20, 2.05, 0.85, "Simple DMA", "Master ID = 2\nD-SRAM ↔ NPU")

    add_block(
        slide, 0.65, 2.35, 6.55, 0.82,
        "soc_bus: Harvard Dual-Channel & 3-Master Round-Robin Arbiter",
        "Kênh I-SRAM (CPU0/CPU1/D-Bus)  |  Kênh D/MMIO (CPU0/CPU1/DMA)  |  Boot-Lock & Orphan-Drop",
        fill_color=BLUE_SOFT, border_color=BLUE_ACCENT, title_size=10.5,
    )

    add_block(slide, 0.65, 3.48, 2.05, 0.90, "I-SRAM (4 KB)", "sram_2k_macro #0\n0x0000_0000–0FFF")
    add_block(slide, 2.90, 3.48, 2.05, 0.90, "D-SRAM (4 KB)", "sram_2k_macro #1\n0x0000_1000–1FFF")
    add_block(slide, 5.15, 3.48, 2.05, 0.90, "Mini-NPU (4×4)", "16 PE + ReLU/Clamp\n0x1000_0000", fill_color=GREEN_SOFT, border_color=GREEN_TEXT, title_color=GREEN_TEXT)

    for cx in (1.67, 3.92, 6.17):
        add_rule(slide, cx - 0.015, 2.05, 0.03, 0.30, BLUE_NAVY)
        add_rule(slide, cx - 0.015, 3.17, 0.03, 0.31, BLUE_NAVY)

    add_rule(slide, 0.65, 4.62, 6.55, 0.025, BLUE_ACCENT)
    periphs = [
        ("Timer 32b", "0x2000_0000"),
        ("UART 8N1", "0x2000_0100"),
        ("GPIO 16b", "0x2000_0200"),
        ("HW CRC32", "0x2000_0300"),
        ("SPI Master", "0x2000_0400"),
        ("SysCtrl/SMP", "0x2000_0500"),
    ]
    pw = 1.03
    gap = 0.074
    for i, (pname, paddr) in enumerate(periphs):
        px = 0.65 + i * (pw + gap)
        add_rule(slide, px + pw / 2 - 0.012, 4.645, 0.024, 0.255, BLUE_ACCENT)
        add_block(slide, px, 4.90, pw, 0.85, pname, paddr, fill_color=WHITE, border_color=TEXT_MUTED, title_size=9.0, sub_size=7.4)

    add_text(
        slide, 0.65, 5.95, 6.55, 0.80,
        "16 module RTL chuẩn Verilog-2001 (`default_nettype none/wire); Reset bất đồng bộ mức thấp (Scan-DRC clean); 20 Primary Inputs / 37 Primary Outputs.",
        size=10.5, italic=True, color=TEXT_MUTED,
    )

    add_text(slide, 7.50, 1.15, 5.18, 0.35, "Bản đồ Địa chỉ MMIO & Firmware Tự kiểm", size=13.5, bold=True, color=BLUE_NAVY)
    mmap = [
        ["0x0000_0000–01FF", "I-SRAM Boot (512 B) — BOOT_LOCK"],
        ["0x0000_0200–0FFF", "I-SRAM App (3,5 KB) — macro #0"],
        ["0x0000_1000–1FFF", "Shared D-SRAM (4 KB) — byte/hw/word"],
        ["0x1000_0000–00FF", "Mini-NPU 4×4 (A/B_PACK, C[0..15])"],
        ["0x1000_0100–01FF", "Simple DMA (SRC, DST, LEN, START)"],
        ["0x2000_0000–04FF", "Timer, UART 8N1, GPIO, CRC32, SPI"],
        ["0x2000_0500–05FF", "SysCtrl: WDT, SPINLOCK, MBOX, PERF"],
    ]
    add_table_data(
        slide, 7.50, 1.56, 5.18, 3.65,
        [1.92, 3.26],
        ["Dải địa chỉ", "Phân vùng / Vai trò"],
        mmap,
        header_size=9.5, body_size=9.0,
    )
    add_bullets(
        slide, 7.50, 5.36, 5.18, 1.45,
        [
            ("soc_full_test.hex (438w): ", "Dual-Core SMP, DMA→NPU, SPI, WDT reboot."),
            ("bootloader.hex (85w): ", "Nạp UART + CRC-32, khóa BOOT_LOCK=1."),
            ("soc_cov_closure.hex (721w): ", "Đóng độ phủ 92,57% toàn bộ DUT."),
        ],
        size=10.5, space_after=4.5,
    )
    set_notes(slide, "Kiến trúc tĩnh soc_top và Memory Map 32-bit.")


def build_slide_06_microarch(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 6, "Điểm nhấn Vi kiến trúc RTL & Bảo mật Phần cứng")

    add_text(slide, MX, 1.15, 5.7, 0.35, "1. Dual-Core RV32I SMP & Tối ưu RTL", size=15.0, bold=True, color=BLUE_NAVY)
    add_rule(slide, MX, 1.54, 5.7, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, MX, 1.72, 5.7, 4.95,
        [
            ("Pipeline 5 tầng tách stall: ", "Tách stall front/back chống deadlock load-use; bảo toàn thanh ghi ra khi JAL/JALR sau LW/SW."),
            ("ALU dùng chung phần cứng: ", "Shared Adder + Unified Barrel Shifter cắt giảm -27,7% diện tích cell (Yosys GPDK45: 1.670 → 1.207 µm²)."),
            ("Bus 3-Master Round-Robin: ", "Phân xử công bằng CPU0 / CPU1 / DMA; cờ reg_isram_drop / reg_d_drop triệt tiêu orphan ready khi soft-reset."),
            ("Đồng bộ đa nhân SMP: ", "Thanh ghi HART_ID, CORE1_BOOT_PC, Atomic SPINLOCK, Mailbox 2 chiều và bộ đếm MCYCLE / MINSTRET0 / MINSTRET1."),
        ],
        size=12.3, space_after=10.5,
    )

    rx = MX + 6.15
    add_text(slide, rx, 1.15, 5.88, 0.35, "2. Bảo mật Khởi động, WDT & Mini-NPU", size=15.0, bold=True, color=BLUE_NAVY)
    add_rule(slide, rx, 1.54, 5.88, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, rx, 1.72, 5.88, 4.95,
        [
            ("Secure UART Bootloader: ", "Đồng bộ 0x7F→'y', nạp mã vào App Region, kiểm tra phần cứng HW CRC-32 (IEEE 802.3): sai trả NAK (0x15), đúng trả EOT (0x04)."),
            ("Khóa vùng Boot (BOOT_LOCK): ", "Bit RW1S khóa ghi cứng 0x0000_0000–0x01FF ở cấp bus; mọi ghi trái phép đều bị chặn và bật cờ boot_viol."),
            ("Watchdog Timer (0x5A5AA5A5): ", "Phát xung reset mềm đưa CPU0/DMA/Bus về trạng thái sạch và tự động park CPU1 (core1_en=0)."),
            ("Mini-NPU 4×4 + DMA: ", "Diagonal Systolic Skewing + operand isolation, tầng hậu xử lý ReLU / Arithmetic Right Shift / INT8 Clamp + nạp gói A_PACK/B_PACK."),
        ],
        size=12.3, space_after=10.5,
    )
    set_notes(slide, "Tổng hợp đặc điểm vi kiến trúc RTL của 16 module trong soc_top.")


def build_slide_07_soc_runtime_flow(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 7, "Cơ chế Vận hành SoC (Runtime Execution Flow)")

    lx = MX
    lw = 5.75
    add_text(slide, lx, 1.10, lw, 0.32, "Luồng 1: Khởi động & Nạp Firmware Bảo mật (bootloader.s)", size=13.2, bold=True, color=BLUE_NAVY)
    add_rule(slide, lx, 1.44, lw, 0.015, BLUE_ACCENT)

    add_block(slide, lx, 1.56, lw, 0.68, "1. Cold Reset — CPU0 Boot tại 0x0000_0000", "CPU1 bị giữ trạng thái park (core1_en = 0); bật UART CTRL = 1", fill_color=BLUE_SOFT, border_color=BLUE_NAVY, title_size=10.0, sub_size=8.6)
    add_arrow_down(slide, lx + lw / 2, 2.26, 0.18)

    add_block(slide, lx, 2.46, lw, 0.72, "2. Bắt tay Sync (Timeout 4.096 vòng)", "Host gửi 0x7F → SoC trả 'y' (0x79) & reset HW CRC-32\n(Nếu timeout không có Host → khóa BOOT_LOCK=1, nhảy App sẵn có)", fill_color=BOX_FILL, border_color=BLUE_ACCENT, title_size=10.0, sub_size=8.4)
    add_arrow_down(slide, lx + lw / 2, 3.20, 0.18)

    add_block(slide, lx, 3.40, lw, 0.72, "3. Nạp N Words vào I-SRAM (0x0000_0200)", "Nhận từng word 32-bit (LE) → ghi App Region + đẩy song song vào\nHW CRC32.DATA_WORD → gửi phản hồi ACK (0x06) sau mỗi word", fill_color=BOX_FILL, border_color=BLUE_ACCENT, title_size=10.0, sub_size=8.4)
    add_arrow_down(slide, lx + lw / 2, 4.14, 0.18)

    add_block(slide, lx, 4.34, lw, 0.62, "4. Đối chiếu HW CRC32.RESULT == expected_crc ?", "Kiểm tra tính toàn vẹn firmware bằng phần cứng IEEE 802.3", fill_color=AMBER_SOFT, border_color=AMBER_TEXT, title_color=AMBER_TEXT, title_size=10.0, sub_size=8.4)

    add_arrow_down(slide, lx + 1.35, 4.98, 0.18, RED_TEXT)
    add_arrow_down(slide, lx + lw - 1.45, 4.98, 0.18, GREEN_TEXT)
    add_block(slide, lx, 5.18, 2.72, 1.48, "SAI CRC → TỪ CHỐI", "Trả NAK (0x15)\nKhông bật BOOT_LOCK\nKhông chạy App, chờ nạp lại", fill_color=RED_SOFT, border_color=RED_TEXT, title_color=RED_TEXT, title_size=9.8, sub_size=8.6)
    add_block(slide, lx + 2.95, 5.18, 2.80, 1.48, "ĐÚNG CRC → CHẠY APP", "Trả EOT (0x04) → BOOT_LOCK=1\nKhóa cứng ghi 0x0000–01FF\nNhảy vào 0x0000_0200 (GPIO=0xCAFE)", fill_color=GREEN_SOFT, border_color=GREEN_TEXT, title_color=GREEN_TEXT, title_size=9.8, sub_size=8.6)

    rx = MX + 6.18
    rw = 5.85
    add_text(slide, rx, 1.10, rw, 0.32, "Luồng 2: Vận hành Dual-Core SMP, DMA→NPU & WDT Reboot", size=13.2, bold=True, color=BLUE_NAVY)
    add_rule(slide, rx, 1.44, rw, 0.015, BLUE_ACCENT)

    add_block(slide, rx, 1.56, rw, 0.72, "1. Kiểm tra Nguồn Boot (WDT_CTRL.wdt_expired)", "Bit[1]=0 → Cold Boot (chạy Stage 1)\nBit[1]=1 → Post-WDT Reboot (nhảy thẳng Stage 2 xác minh phục hồi)", fill_color=BLUE_SOFT, border_color=BLUE_NAVY, title_size=10.0, sub_size=8.4)
    add_arrow_down(slide, rx + rw / 2, 2.30, 0.18)

    add_block(slide, rx, 2.50, rw, 0.80, "2. Tăng tốc Phần cứng: Simple DMA → Mini-NPU 4×4", "CPU0 ghi ma trận A, B vào D-SRAM → kích DMA (Master ID 2) stream sang\nNPU (A_PACK/B_PACK) → Systolic 16 PE + ReLU/Shift/Clamp8 → đọc C[0..15]", fill_color=GREEN_SOFT, border_color=GREEN_TEXT, title_color=GREEN_TEXT, title_size=10.0, sub_size=8.3)
    add_arrow_down(slide, rx + rw / 2, 3.32, 0.18)

    add_block(slide, rx, 3.52, rw, 0.88, "3. Chạy song song Dual-Core SMP (CPU0 + CPU1)", "CPU0 ghi CORE1_BOOT_PC & bật CORE1_CTRL.en=1 thả CPU1 cùng chạy:\nPhân biệt HART_ID, tranh chấp Atomic SPINLOCK, gửi nhận MBOX_0TO1/1TO0\n& chia sẻ Bus 3-Master Round-Robin (CPU0 / CPU1 / DMA) không chết đói", fill_color=BOX_FILL, border_color=BLUE_ACCENT, title_size=10.0, sub_size=8.3)
    add_arrow_down(slide, rx + rw / 2, 4.42, 0.18)

    add_block(slide, rx, 4.62, rw, 0.82, "4. Stage 1 (GPIO=0xA55A, cyc 2.809) → Watchdog Expiry", "Để WDT đếm về 0 (cyc 2.890) → phát xung o_wdt_rst đúng 1 chu kỳ:\nReset mềm CPU0/DMA/Bus/Spinlock + tự động park CPU1 (core1_en=0)", fill_color=AMBER_SOFT, border_color=AMBER_TEXT, title_color=AMBER_TEXT, title_size=10.0, sub_size=8.3)
    add_arrow_down(slide, rx + rw / 2, 5.46, 0.18)

    add_block(slide, rx, 5.66, rw, 1.00, "5. Stage 2 — Xác minh Phục hồi & Đo Hiệu năng (cyc 2.991)", "Xác nhận wdt_expired=1, core1_en=0, xuất GPIO=0xBEEF\nPerf Counters: MCYCLE=2753 | MINSTRET0=696 | MINSTRET1=246 → CPI = 2,92", fill_color=GREEN_SOFT, border_color=GREEN_TEXT, title_color=GREEN_TEXT, title_size=10.0, sub_size=8.4)
    set_notes(slide, "Mô tả đầy đủ luồng Secure Bootloader và luồng Dual-Core SMP + DMA->NPU + Watchdog Reboot.")


def build_slide_08_mini_npu_detail(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 8, "Giải phẫu Bộ Tăng tốc Mini-NPU (4×4 Systolic Array + Post-Proc)")

    add_block(slide, MX, 1.15, 2.35, 1.25, "1. Nạp Ma trận A, B", "A_PACK / B_PACK (4B/word)\nDMA nạp 16B trong 4 ghi\nhoặc CPU ghi A_DATA/B_DATA", fill_color=BLUE_SOFT, border_color=BLUE_NAVY, title_size=9.8, sub_size=8.2)
    add_arrow_right(slide, MX + 2.40, 1.77, 0.22)

    add_block(slide, MX + 2.67, 1.15, 2.65, 1.25, "2. Diagonal Skewing", "Hàng i của A, cột j của B\ntrễ pha theo step = i+k, j+k\nA[i][k] gặp B[k][j] tại PE(i,j)", fill_color=BOX_FILL, border_color=BLUE_ACCENT, title_size=9.8, sub_size=8.2)
    add_arrow_right(slide, MX + 5.37, 1.77, 0.22)

    add_block(slide, MX + 5.64, 1.15, 3.10, 1.25, "3. Mảng Systolic 4×4 (16 PE)", "Output-Stationary: INT8 × INT8\n→ Accumulator 20-bit có dấu\nOperand Isolation · 10 chu kỳ xong", fill_color=GREEN_SOFT, border_color=GREEN_TEXT, title_color=GREEN_TEXT, title_size=9.8, sub_size=8.2)
    add_arrow_right(slide, MX + 8.79, 1.77, 0.22)

    add_block(slide, MX + 9.06, 1.15, 2.97, 1.25, "4. Hậu xử lý AI (R_POST)", "ReLU (nếu < 0 → 0)\n→ Dịch phải số học (>>> 0..15)\n→ Bão hòa INT8 [-128, 127]", fill_color=AMBER_SOFT, border_color=AMBER_TEXT, title_color=AMBER_TEXT, title_size=9.8, sub_size=8.2)

    add_text(slide, MX, 2.62, 6.20, 0.32, "Bộ tăng tốc làm gì? (Hạt nhân GEMM INT8 cho AI biên)", size=13.5, bold=True, color=BLUE_NAVY)
    add_rule(slide, MX, 2.96, 6.20, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, MX, 3.12, 6.20, 3.65,
        [
            ("Bài toán cốt lõi: ", "Tính phép nhân ma trận có dấu C = A × B (4×4 INT8 → 20-bit) + kích hoạt phi tuyến ReLU + lượng tử hóa (requantization) về INT8 — khối tính nặng nhất của lớp Conv2D / Fully-Connected trong AI."),
            ("Tăng tốc mạnh so với RV32I thuần: ", "Lõi RV32I không có lệnh nhân phần cứng (phải nhân lặp bằng phần mềm tốn hàng trăm chu kỳ/lệnh); Mini-NPU tính song song 16 PE (64 phép MAC) gói gọn đúng 10 chu kỳ xung nhịp (step_cnt == 4'd10)."),
            ("Tiết kiệm năng lượng mức vi kiến trúc (pe.v): ", "Kỹ thuật Operand Isolation khóa đầu vào bộ nhân 8×8 về 0 khi valid_in = 0, chặn hoàn toàn chuyển mạch thừa trên cả 16 PE."),
            ("Thân thiện với DMA (accel_wrapper.v): ", "Thanh ghi A_PACK (0x28) và B_PACK (0x2C) tự gói 4 byte/word & auto-increment A_IDX+=4 để DMA stream thẳng từ D-SRAM không cần CPU can thiệp."),
        ],
        size=10.8, space_after=6.5,
    )

    rx = MX + 6.50
    rw = CW - 6.50
    add_text(slide, rx, 2.62, rw, 0.32, "Thanh ghi MMIO (0x1000_0000) & Thực chứng", size=13.5, bold=True, color=BLUE_NAVY)
    reg_rows = [
        ["0x00 / 0x04", "CTRL / STATUS", "start/clear (W1P); busy & done sticky"],
        ["0x08–0x14", "A/B_IDX, A/B_DATA", "Nạp/đọc lẻ từng phần tử INT8 (auto++)"],
        ["0x28 / 0x2C", "A_PACK / B_PACK", "Ghi 4 byte/lần (DMA stream, IDX+=4)"],
        ["0x18 / 0x1C", "R_IDX / R_DATA", "Chọn (row,col) đọc tích lũy 20-bit thô"],
        ["0x20 / 0x24", "POST_CFG / R_POST", "Cấu hình ReLU, shift 0..15, clamp INT8"],
    ]
    add_table_data(
        slide, rx, 3.00, rw, 2.35,
        [1.15, 1.55, rw - 2.70],
        ["Offset", "Thanh ghi", "Chức năng"],
        reg_rows,
        header_size=8.8, body_size=8.5,
    )

    add_block(
        slide, rx, 5.48, rw, 1.30,
        "Thực chứng trong soc_full_test.s & UVM (80 giao dịch, 0 mismatch)",
        "A[0]=[1, 2, -3, 4] × B → Hàng 0 C = [29, 1, -18, 44]; Hàng 1 = [-57, 43, 22, -48]\nKiểm khớp 16/16 phần tử C và 20/20 cross POST_CFG (cg_npu_post = 100%) trên RTL, UVM & GLS.",
        fill_color=GREEN_SOFT, border_color=GREEN_TEXT, title_color=GREEN_TEXT, title_size=9.2, sub_size=8.2,
    )
    set_notes(slide, "Giải thích chi tiết chức năng bộ tăng tốc Mini-NPU 4x4, cơ chế Diagonal Skewing, Operand Isolation và thanh ghi MMIO.")


def build_slide_09_updateability(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 9, "Khả năng Cập nhật Hệ thống (Firmware OTA & Trọng số Mini-NPU)")

    lx = MX
    lw = 5.82
    add_text(slide, lx, 1.12, lw, 0.34, "1. Cập nhật Firmware tại Hiện trường (Secure UART OTA)", size=14.0, bold=True, color=BLUE_NAVY)
    add_rule(slide, lx, 1.50, lw, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, lx, 1.66, lw, 3.60,
        [
            ("CÓ hỗ trợ cập nhật phần mềm động: ", "Không cần tổng hợp lại phần cứng hay thay ROM — máy chủ gửi trực tiếp file nhị phân ứng dụng mới (app_update.hex, tối đa 3,5 KB) qua cổng UART 8N1 (scripts/uart_flasher.py)."),
            ("Kiến trúc 2 phân vùng I-SRAM: ", "Vùng Boot (0x0000_0000–01FF, 512 B) chứa Bootloader cố định; vùng App (0x0000_0200–0FFF, 3,5 KB) cho phép ghi đè ứng dụng mới qua kênh D-Bus → I-SRAM."),
            ("Bảo vệ toàn vẹn bằng HW CRC-32: ", "Mọi firmware mới bị lỗi dù chỉ 1 bit đều bị Bootloader từ chối (trả NAK 0x15), tuyệt đối không cho chạy mã hỏng."),
            ("Khóa chống phá Bootloader (BOOT_LOCK): ", "Sau khi kiểm khớp CRC (EOT 0x04), thanh ghi RW1S khóa cứng vùng Boot ở cấp bus cho tới lần Hard Reset kế tiếp."),
        ],
        size=11.3, space_after=7.5,
    )
    add_block(
        slide, lx, 5.42, lw, 1.32,
        "Bằng chứng Update Firmware đã Chạy thật (PASS 100%)",
        "Xcelium RTL + Post-PnR GLS (24.032.675 ns, baud 868) + UVM soc_bootloader_test:\nPhase A từ chối CRC lỗi (NAK 0x15) → Phase B nạp app mới thành công (GPIO=0xCAFE, UART=\"OK!\").",
        fill_color=GREEN_SOFT, border_color=GREEN_TEXT, title_color=GREEN_TEXT, title_size=9.8, sub_size=8.6,
    )

    rx = MX + 6.21
    rw = 5.82
    add_text(slide, rx, 1.12, rw, 0.34, "2. Cập nhật Trọng số, Dữ liệu & Cấu hình Mini-NPU Động", size=14.0, bold=True, color=BLUE_NAVY)
    add_rule(slide, rx, 1.50, rw, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, rx, 1.66, rw, 3.60,
        [
            ("KHÔNG hardcode ma trận hay trọng số: ", "Cả 2 bộ đệm reg_mat_a[0:15] (activation) và reg_mat_b[0:15] (weight) nằm trên thanh ghi MMIO — cập nhật tự do trước mỗi lượt tính CTRL.start."),
            ("2 chế độ cập nhật linh hoạt: ", "Cập nhật nhanh cả ma trận qua DMA + A_PACK/B_PACK (4 word/ma trận), hoặc cập nhật lẻ từng trọng số qua A_IDX/A_DATA và B_IDX/B_DATA."),
            ("Cập nhật động tầng Hậu xử lý (POST_CFG): ", "Firmware thay đổi tức thời relu_en, hệ số dịch phải shift (0..15) và clamp8_en giữa các tầng mạng mà không cần nạp lại phần cứng."),
            ("Sẵn sàng mở rộng Tiling ma trận lớn: ", "CPU0/CPU1 kết hợp DMA có thể chia nhỏ ma trận lớn thành các khối 4×4 và nạp cuốn chiếu liên tục qua D-SRAM (4 KB)."),
        ],
        size=11.3, space_after=7.5,
    )
    add_block(
        slide, rx, 5.42, rw, 1.32,
        "Bằng chứng Update Động NPU & DMA (UVM 100%)",
        "soc_cov_closure_test & soc_full_selfcheck_test nạp liên tiếp nhiều bộ A, B, POST_CFG khác nhau:\ncg_npu_post = 100% (20/20 cross) · cg_dma_bus = 100% (36/36 cross) · 0 Scoreboard Mismatches.",
        fill_color=BLUE_SOFT, border_color=BLUE_ACCENT, title_color=BLUE_NAVY, title_size=9.8, sub_size=8.6,
    )
    set_notes(slide, "Hệ thống hỗ trợ cập nhật cả Firmware tại hiện trường qua UART Secure Bootloader và cập nhật trọng số/dữ liệu/POST_CFG động cho Mini-NPU.")


def build_slide_10_bonus_proof(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 10, "Chứng minh Toàn bộ các Hạng mục Điểm Cộng (Bonus Proof Matrix)")

    bonus_rows = [
        ["1. Dual-Core RV32I SMP\n(u_cpu0 + u_cpu1)", "HART_ID, CORE1_BOOT_PC, Atomic SPINLOCK, Mailbox 2 chiều, Perf Counters", "RTL/GLS: MINSTRET0=696, MINSTRET1=246 (CPI=2,92); Vivado giữ đủ 2 lõi (1.580 & 1.529 LUT); cg_dualcore_smp = 100%."],
        ["2. Dual-SRAM Harvard &\nBus 3-Master Round-Robin", "2× Hard Macro sram_2k_macro (8 KB), trọng tài công bằng CPU0/CPU1/DMA", "Innovus GUI Multi-Macro Floorplan (Halo 8 µm); SVA cov_rr_3way_contend HIT; cg_sram_rmw = 96,87%; Orphan-Drop clean."],
        ["3. Mini-NPU 4×4 Post-Proc\n& Simple DMA Master", "16 PE Diagonal Skewing, Operand Isolation, ReLU/Shift/Clamp8, A/B_PACK", "Khớp 16/16 phần tử C; UVM Scoreboard 80 giao dịch NPU (0 mismatch); cg_npu_post = 100% (20/20), cg_dma_bus = 100% (36/36)."],
        ["4. Security & Lifecycle\n(OTA + CRC32 + WDT)", "Secure UART Bootloader, HW CRC-32 IEEE, BOOT_LOCK (RW1S), Watchdog", "GLS Bootloader PASS (NAK 0x15 → EOT 0x04, 0xCAFE, \"OK!\"); SVA ast_boot_lock & ast_wdt PASS 100%; cg_security_wdt = 100%."],
        ["5. Ngoại vi Mở rộng &\nTối ưu Vi kiến trúc ALU", "SPI Master đủ 4 mode (CPOL, CPHA), Unified Barrel Shifter + Shared Adder", "cg_spi_master = 100% (40/40 cross, 4 mức clkdiv); ALU giảm -27,7% diện tích cell (1.670 → 1.207 µm² trên Yosys GPDK45)."],
        ["6. Flow Công nghiệp &\nVoltus IR-Drop + Hậu kiểm", "UVM 92,57%, LEC 3/3, GLS 3/3, ICG (-49% Pwr), Faraday 7 điểm, Tempus & Voltus", "6/6 UVM PASS (11/11 SVA), 0 Non-Eq LEC, FP6 +0,034 ns / 0 DRC, Voltus IR-Drop 0,176/0,199 mV (0 lỗi), Hậu kiểm 0 CRITICAL."],
    ]
    add_table_data(
        slide, MX, 1.15, CW, 5.55,
        [2.35, 3.60, CW - 5.95],
        ["Gói Điểm Cộng (Bonus)", "Tính năng Kỹ thuật Triển khai", "Bằng chứng Thực nghiệm Đo được (Log / GUI / Coverage)"],
        bonus_rows,
        header_size=10.0, body_size=9.3,
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri == 5 else (WHITE if ri % 2 == 0 else ROW_ALT),
    )
    set_notes(slide, "Bảng đối chiếu chứng minh từng hạng mục bonus bằng số liệu đo thật, coverage 100%, SVA, Voltus và ảnh GUI.")


def build_slide_11_dv_architecture(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 11, "Kiến trúc Môi trường Kiểm chứng DV (UVM-1.1d + SVA)")

    env_box = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(0.65), Inches(1.12), Inches(6.75), Inches(5.65))
    env_box.adjustments[0] = 0.03
    env_box.fill.solid()
    env_box.fill.fore_color.rgb = ROW_ALT
    env_box.line.color.rgb = BLUE_NAVY
    env_box.line.width = Pt(1.2)
    env_box.shadow.inherit = False
    add_text(slide, 0.80, 1.18, 6.45, 0.28, "tb_soc_uvm_top / soc_env (UVM-1.1d trên QuestaSim 2021.2_1)", size=10.5, bold=True, color=BLUE_NAVY)

    add_block(slide, 0.85, 1.54, 3.25, 1.12, "soc_scoreboard (5 Ref Models)", "CRC-32 IEEE · Mini-NPU 4×4 + Post\nSMP/SysCtrl · SPI 4-Mode · Bootloader\nTự đối chiếu → 0 Mismatches", fill_color=GREEN_SOFT, border_color=GREEN_TEXT, title_color=GREEN_TEXT, title_size=9.8, sub_size=8.2)
    add_block(slide, 4.30, 1.54, 2.90, 1.12, "soc_coverage (8 Covergroups)", "46 Coverpoints/Crosses · 339 Bins\nUART, RV32I Hazards, RMW, NPU,\nDMA, SPI, Security/WDT, SMP", fill_color=BLUE_SOFT, border_color=BLUE_ACCENT, title_size=9.8, sub_size=8.2)

    add_block(slide, 0.85, 2.96, 1.48, 0.92, "uart_agent", "Active 8N1\nBơm nhiễu/CRC", fill_color=WHITE, border_color=BLUE_ACCENT, title_size=9.2, sub_size=7.8)
    add_block(slide, 2.45, 2.96, 1.48, 0.92, "gpio_agent", "Active 16b\nCorner/Random", fill_color=WHITE, border_color=BLUE_ACCENT, title_size=9.2, sub_size=7.8)
    add_block(slide, 4.05, 2.96, 1.48, 0.92, "spi_agent", "Responder\n4-mode Loopback", fill_color=WHITE, border_color=BLUE_ACCENT, title_size=9.2, sub_size=7.8)
    add_block(slide, 5.65, 2.96, 1.55, 0.92, "sys_tap_agent", "Passive White-box\nBus/CPU/NPU/DMA", fill_color=AMBER_SOFT, border_color=AMBER_TEXT, title_color=AMBER_TEXT, title_size=9.2, sub_size=7.8)

    for cx in (1.59, 3.19, 4.79, 6.42):
        add_rule(slide, cx - 0.012, 2.66, 0.024, 0.30, BLUE_ACCENT)

    add_block(slide, 0.85, 4.14, 4.68, 0.44, "soc_pin_if (Black-box Top Pins + Backdoor I-SRAM Load)", "", fill_color=BLUE_SOFT, border_color=BLUE_NAVY, title_size=8.8)
    add_block(slide, 5.65, 4.14, 1.55, 0.44, "soc_tap_if", "", fill_color=AMBER_SOFT, border_color=AMBER_TEXT, title_color=AMBER_TEXT, title_size=8.8)

    for cx in (1.59, 3.19, 4.79, 6.42):
        add_rule(slide, cx - 0.012, 3.88, 0.024, 0.26, BLUE_NAVY)

    add_block(slide, 0.85, 4.86, 4.15, 1.66, "DUT: soc_top (RTL Đóng băng 100%)", "Dual-Core RV32I + 2× SRAM + Bus 3-Master RR\nMini-NPU 4×4 + Simple DMA + 6 Ngoại vi\n(Không chỉnh sửa 1 dòng RTL khi kiểm chứng)", fill_color=WHITE, border_color=BLUE_NAVY, title_size=10.2, sub_size=8.6)
    add_block(slide, 5.20, 4.86, 2.00, 1.66, "bind soc_sva\n(11 Assertions +\n4 Cover Props)", "Boot-Lock bất biến\nWDT 1-cycle + Park\nHandshake & RR Fair", fill_color=RED_SOFT, border_color=RED_TEXT, title_color=RED_TEXT, title_size=9.4, sub_size=8.0)

    add_rule(slide, 2.90, 4.58, 0.028, 0.28, BLUE_NAVY)
    add_rule(slide, 6.42, 4.58, 0.024, 0.28, AMBER_TEXT)
    add_rule(slide, 5.00, 5.68, 0.20, 0.03, RED_TEXT)

    rx = 7.65
    rw = 5.03
    add_text(slide, rx, 1.12, rw, 0.34, "5 Nhóm Tính chất SVA (bind soc_sva.sv)", size=13.5, bold=True, color=BLUE_NAVY)
    add_rule(slide, rx, 1.48, rw, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, rx, 1.64, rw, 5.10,
        [
            ("1. Boot-Lock Immutability: ", "Khi BOOT_LOCK=1 không thể xóa nếu không Hard Reset; cấm mọi lệnh ghi vào 0x000..0x1FF và bật boot_lock_viol."),
            ("2. Watchdog 1-Cycle & Park Core 1: ", "Khi wdt_cnt==0 phải phát o_wdt_rst đúng 1 chu kỳ, đặt wdt_expired=1 và lập tức hạ core1_en=0."),
            ("3. Handshake Stability (CPU0/1/DMA): ", "Giữ ổn định addr/we/be/wdata khi chờ ready trên Bus, đồng thời loại bỏ orphan ready khi soft-reset."),
            ("4. Core 1 Reset Isolation: ", "Khi CPU1 đang park/reset không được phát sinh yêu cầu ghi rác lên I-SRAM/D-SRAM."),
            ("5. Round-Robin Zero-Starvation: ", "Đảm bảo cả 3 Master (CPU0, CPU1, DMA) cùng tranh chấp đều được cấp quyền công bằng (cov_rr_3way_contend hit)."),
        ],
        size=10.8, space_after=7.5,
    )
    set_notes(slide, "Kiến trúc UVM-1.1d + SVA kiểm chứng cả Black-box và White-box.")


def build_slide_12_dv_cov_closure(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 12, "Chiến lược Testcase DV & Đóng Độ phủ UVM (70,01% → 92,57%)")

    test_rows = [
        ["soc_full_selfcheck_test", "101", "PASS (0 err)", "Full ISA, DMA→NPU, SPI 4-mode, Dual-Core SMP, WDT Reboot (2.991 cyc, CPI=2,92)"],
        ["soc_bootloader_test", "202", "PASS (0 err)", "Bơm nhiễu UART + CRC sai 1-bit/nhiều-bit (NAK 0x15) → nạp chuẩn (EOT 0x04, BOOT_LOCK=1)"],
        ["soc_random_stress_test", "301, 302, 303", "PASS (3/3)", "Độ dài N ngẫu nhiên [2..43], Sync Timeout nhảy App, GPIO random, stress 61.306 cyc"],
        ["soc_cov_closure_test", "401", "PASS (0 err)", "Firmware 721w đóng lỗ hổng: RMW I/D-SRAM, 3-way RR, 40 cross SPI, 36 cross DMA, UART glitch"],
    ]
    add_table_data(
        slide, MX, 1.12, CW, 2.25,
        [2.50, 1.30, 1.35, CW - 5.15],
        ["Kịch bản Test UVM (6/6 PASS)", "Seed", "Trạng thái", "Phạm vi kích thích & Đóng lỗ hổng"],
        test_rows,
        header_size=9.5, body_size=9.2,
        alignments=[PP_ALIGN.LEFT, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.LEFT],
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri == 3 else (WHITE if ri % 2 == 0 else ROW_ALT),
    )

    add_text(slide, MX, 3.55, 6.25, 0.30, "Đối chiếu Độ phủ UVM (Baseline 25/11 → Mục 6 27/11)", size=12.5, bold=True, color=BLUE_NAVY)
    cov_rows = [
        ["Total Coverage (filtered)", "70,01%", "92,57%", "+22,56%"],
        ["SVA Assertions / Directives", "10/11 · 3/4", "11/11 · 4/4 (100%)", "+9,1% / +25%"],
        ["Functional Covergroups (8)", "70,71%", "98,29% (6/8 = 100%)", "+27,58%"],
        ["FSM States (39 states)", "94,87%", "100,00% (39/39)", "+5,13%"],
        ["Statements / Branches (DUT)", "67,35% / 42,02%", "98,02% / 94,43%", "+30,7% / +52,4%"],
        ["Toggles / Expressions (DUT)", "75,30% / 77,47%", "84,18% / 88,27%", "+8,9% / +10,8%"],
    ]
    add_table_data(
        slide, MX, 3.90, 6.25, 2.85,
        [2.30, 1.25, 1.65, 1.05],
        ["Chỉ số vcover (merged.ucdb)", "Trước", "Sau Mục 6", "Δ"],
        cov_rows,
        header_size=8.8, body_size=8.7,
        alignments=[PP_ALIGN.LEFT, PP_ALIGN.RIGHT, PP_ALIGN.RIGHT, PP_ALIGN.RIGHT],
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri in (0, 1, 2) else (WHITE if ri % 2 == 0 else ROW_ALT),
    )

    rx = 7.15
    rw = 5.53
    add_text(slide, rx, 3.55, rw, 0.30, "Chuẩn hóa Scope & Giải trình 30 Bins Chưa Hit", size=12.5, bold=True, color=BLUE_NAVY)
    add_rule(slide, rx, 3.88, rw, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, rx, 4.02, rw, 2.80,
        [
            ("Chuẩn hóa vopt (+cover=bcesft+soc_top.): ", "Tách sạch mã testbench UVM khỏi code coverage DUT (trước đó đo nhầm cả nhánh uvm_error/uvm_fatal của testbench), giữ nguyên 100% RTL."),
            ("6/8 Covergroups đạt 100%: ", "cg_uart_boot, cg_npu_post (20/20), cg_dma_bus (36/36), cg_spi_master (40/40), cg_security_wdt, cg_dualcore_smp."),
            ("Minh bạch 30/339 bins (structurally unreachable): ", "26 bins thuộc cg_rv32i_hazards do I-Fetch 2 chu kỳ khiến reg_ifid_valid & reg_idex_valid không đồng thời bằng 1; 4 bins thuộc căn pha RMW D-SRAM."),
        ],
        size=10.3, space_after=6.0,
    )
    set_notes(slide, "Chiến lược 4 testcase / 6 seeds và kết quả đóng độ phủ từ 70,01% lên 92,57%.")


def build_slide_13_vm2_uvm_logs(prs: Presentation):
    build_single_image_slide(
        prs, 13,
        "Bằng chứng Thực nghiệm Server vm2: UVM 6/6 PASS & Coverage 92,57%",
        "vm2_uvm_cov_logs.png",
        "Trích xuất trực tiếp từ QuestaSim-64 2021.2_1 trên server vm2: ",
        "6/6 test PASS với 0 errors, 0 fatals, 0 scoreboard mismatches; vcover merged.ucdb đạt Total Coverage 92,57%, Assertions 11/11 (100%), Directives 4/4 (100%), FSM States 100%.",
        "Ảnh log chạy thật từ server vm2 cho bộ regression UVM 6 tests.",
    )


def build_slide_14_verification_summary(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 14, "Tổng hợp Chuỗi Kiểm chứng 5 Tầng & Phát hiện Lỗi Phần cứng")

    ver_rows = [
        ["1. Verilator 5.029 Lint", "PASS (18 RTL + 2 TB)", "0 errors, 0 warnings (strict Verilog-2001, `default_nettype none/wire)"],
        ["2. Xcelium 24.03 RTL", "PASS 2/2", "tb_soc_full (Stage 1 @ 2.809, WDT @ 2.890, Stage 2 @ 2.991; CPI = 2,92) & tb_soc_bootloader"],
        ["3. QuestaSim UVM-1.1d", "PASS 6/6 runs", "0 UVM_ERR/FATAL, 0 mismatch; Total Coverage 92,57% (SVA 11/11, Covergroups 98,29%, FSM 100%)"],
        ["4. Conformal LEC 24.10", "PASS 3/3 (100%)", "0 Non-Equivalent trên RTL→Syn (4.932), RTL→Base55 (4.932) và RTL→FP6 ICG (4.931)"],
        ["5. Xcelium Post-PnR GLS", "PASS 3/3 (zero-delay)", "Khớp từng chu kỳ RTL trên Base55 (full + bootloader) & FP6 ICG (161 cell ICG)"],
    ]
    add_table_data(
        slide, MX, 1.15, CW, 3.60,
        [2.45, 2.15, CW - 4.60],
        ["Tầng kiểm chứng", "Trạng thái", "Kết quả đo thực tế trên server EDA"],
        ver_rows,
        header_size=10.5, body_size=10.0,
    )

    add_bullets(
        slide, MX, 4.98, CW, 1.85,
        [
            ("Bắt & sửa lỗi phần cứng thật qua Xcelium: ", "Khung truyền UART 8N1 gửi \"OK!\" bị biến dạng ký tự thứ hai do LP_TX_DATA chuyển sớm tại reg_tx_bit==4'd8 (thiếu 1 bit-time Stop bit) → sửa thành 4'd9, vượt qua đồng loạt RTL, UVM 6/6 và Post-PnR GLS."),
            ("Đồng bộ độ phủ UVM: ", "Kết quả đóng phủ Mục 6 (92,57%, 6/6 PASS, 11/11 SVA) đã được đồng bộ thống nhất giữa mã nguồn, báo cáo LaTeX và bộ slide trình chiếu."),
        ],
        size=11.3, space_after=6.5,
    )
    set_notes(slide, "Tổng kết 5 tầng kiểm chứng và lỗi UART TX thật đã phát hiện & vá triệt để.")


def build_slide_15_simvision_full(prs: Presentation):
    build_single_image_slide(
        prs, 15,
        "Minh họa Dạng sóng SimVision 24.03 — Toàn cảnh tb_soc_full",
        "simvision_tb_full.png",
        "Toàn cảnh chạy song song Dual-Core (0 → 30.205 ns): ",
        "Simple DMA (w_dma_m_req) đẩy dữ liệu sang Mini-NPU (w_accel_req), phối hợp SPI (spi_cs_n), UART TX, HW CRC-32 (w_crc_req) và 2 lõi CPU0/CPU1 (reg_pc).",
        "Slide ảnh riêng cho dạng sóng toàn cảnh SimVision 24.03.",
    )


def build_slide_16_simvision_wdt(prs: Presentation):
    build_single_image_slide(
        prs, 16,
        "Minh họa Dạng sóng SimVision — Chi tiết Watchdog Reboot",
        "simvision_wdt_zoom.png",
        "Zoom vùng kích hoạt Watchdog (chu kỳ 2.890 → 2.991): ",
        "wdt_rst phát xung 1 chu kỳ reset mềm đưa CPU0/DMA/Bus về trạng thái sạch, w_core1_rst=1 tự động park CPU1 và gpio_out chuyển đúng A55A → BEEF.",
        "Slide ảnh riêng phóng to vùng Watchdog Reboot trên SimVision.",
    )


def build_slide_17_lec_gls(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 17, "Kiểm tra Tương đương Hình thức (LEC) & Post-PnR GLS")

    lec_rows = [
        ["1. RTL → soc_syn.v", "4.932 / 4.932 EQ", "13 / 13 EQ", "0", "Golden: 80 Unreachable DFF (6 hằng + 74 không tải), 0 Not-mapped."],
        ["2. RTL → Base55 Post-PnR", "4.932 / 4.932 EQ", "13 / 13 EQ", "0", "37 Primary Outputs & 2 Blackbox Hard Macro SRAM Equivalent 100%."],
        ["3. RTL → FP6 ICG Post-ECO", "4.931 / 4.931 EQ", "14 / 14 EQ", "0", "Revised: 161 Unreachable DLAT (khớp 1–1 đúng 161 cell ICG sau -gated_clock)."],
    ]
    add_table_data(
        slide, MX, 1.15, CW, 2.35,
        [2.50, 1.90, 1.35, 0.90, CW - 6.65],
        ["Chặng Conformal LEC 24.10", "Compare Points", "Seq Merge", "Non-Eq", "Giải phẫu Unmapped / Ghi chú"],
        lec_rows,
        header_size=10.0, body_size=10.0,
        alignments=[PP_ALIGN.LEFT, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.LEFT],
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri == 2 else (WHITE if ri % 2 == 0 else ROW_ALT),
    )

    add_text(slide, MX, 3.78, CW, 0.35, "Xác minh Netlist vật lý sau PnR (Post-PnR GLS trên Xcelium 24.03 — Zero-Delay Functional)", size=14.5, bold=True, color=BLUE_NAVY)
    add_rule(slide, MX, 4.18, CW, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, MX, 4.36, CW, 2.45,
        [
            ("tb_soc_full trên Base55 (28.991 module instances, 4.893 UDPs): ", "PASS 100% tại 30.205 ns, khớp tuyệt đối từng chu kỳ với RTL (2.809 / 2.890 WDT / 2.991, MCYCLE=2753, CPI=2,92)."),
            ("tb_soc_bootloader trên Base55 (baudrate thực PR_CLKS_PER_BIT = 868): ", "Testbench nâng cấp cơ chế song công fork/join chuẩn Verilog-2001 đạt PASS 100% tại 24.032.675 ns (Phase A NAK 0x15 → Phase B EOT 0x04, GPIO=0xCAFE, UART=\"OK!\")."),
            ("tb_soc_full trên FP6_icg_u65 Post-ECO (27.283 modules, 5.053 UDPs = 4.892 DFF + 161 ICG latch): ", "PASS 100% tại 30.205 ns, chứng thực 161 mạch khóa xung ICG hoạt động chính xác tuyệt đối, không mất nhịp."),
        ],
        size=11.8, space_after=8.0,
    )
    set_notes(slide, "Conformal LEC 3/3 100% Equivalent & Xcelium Post-PnR GLS 3/3 PASS.")


def build_slide_18_server_logs_lec(prs: Presentation):
    build_single_image_slide(
        prs, 18,
        "Bằng chứng Thực nghiệm Server vm1: Xcelium RTL/GLS & Conformal LEC",
        "server_logs_vm1.png",
        "Log thực chạy trên server asiclab (vm1): ",
        "[1] Xcelium RTL tb_soc_full (CPI x100 = 292), [2] Post-PnR GLS FP6_icg_u65 (khớp 2753/696/246), [3] Bootloader Post-PnR (GPIO=0xcafe, UART=\"OK!\"), [4] Conformal LEC 4.931/4.931 EQ.",
        "Slide ảnh log server vm1 cho Xcelium & Conformal LEC.",
    )


def build_slide_19_genus(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 19, "Tổng hợp Logic Genus 21.10 & Đột phá ICG Clock Gating (Chuẩn Lab 01)")

    genus_rows = [
        ["250,0 MHz (Base)", "4,000 ns", "+0,0001 / 0", "84.598,2 µm²", "5,5978 mW", "Ngưỡng Fmax tổng hợp"],
        ["200,0 MHz (Base)", "5,000 ns", "+0,0009 / 0", "83.267,3 µm²", "4,3985 mW", "Không vi phạm Setup"],
        ["150,0 MHz (Base)", "6,667 ns", "+0,0182 / 0", "82.377,8 µm²", "3,2434 mW", "Không vi phạm Setup"],
        ["100,0 MHz (Base)", "10,000 ns", "+1,3154 / 0", "81.852,4 µm²", "2,1639 mW", "19.257 leaf / 4.895 seq"],
        ["100,0 MHz (ICG)", "10,000 ns", "+0,3001 / 0", "74.051,1 µm²", "0,6488 mW", "-9,53% Area, -70,02% Power (161 ICG)"],
    ]
    add_table_data(
        slide, MX, 1.15, CW, 3.05,
        [2.05, 1.15, 1.55, 1.65, 1.45, CW - 7.85],
        ["Kịch bản (slow 0.9V/125°C)", "Chu kỳ", "WNS / TNS", "Cell Area", "Power (Genus)", "Ghi chú kỹ thuật"],
        genus_rows,
        header_size=9.5, body_size=9.5,
        alignments=[PP_ALIGN.LEFT, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.RIGHT, PP_ALIGN.RIGHT, PP_ALIGN.LEFT],
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri == 4 else (WHITE if ri % 2 == 0 else ROW_ALT),
    )

    add_text(slide, MX, 4.45, 5.75, 0.32, "Cơ chế tiết kiệm -70,02% công suất & -9,53% diện tích", size=13.5, bold=True, color=BLUE_NAVY)
    add_rule(slide, MX, 4.80, 5.75, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, MX, 4.94, 5.75, 1.90,
        [
            ("Chèn 161 cell ICG (TLATNTSCAX*): ", "Khóa xung trực tiếp cho 4.611 / 4.892 flip-flop (94,26%), tiết kiệm trung bình 78,88% chuyển mạch."),
            ("Giảm ngược 9,53% diện tích cell: ", "Thay thế các khối feedback mux 2-vào-1 trên từng bit thanh ghi 32-bit bằng 1 cell ICG dùng chung."),
        ],
        size=11.5, space_after=7.0,
    )

    rx = MX + 6.15
    add_text(slide, rx, 4.45, 5.88, 0.32, "So sánh nhanh công suất Genus @ 5 kịch bản", size=13.5, bold=True, color=BLUE_NAVY)
    add_rule(slide, rx, 4.80, 5.88, 0.015, BLUE_ACCENT)
    bars = [
        ("250M Base", 5.5978, TEXT_MUTED),
        ("200M Base", 4.3985, TEXT_MUTED),
        ("150M Base", 3.2434, TEXT_MUTED),
        ("100M Base", 2.1639, BLUE_ACCENT),
        ("100M ICG",  0.6488, GREEN_TEXT),
    ]
    by = 4.96
    for lbl, val, col in bars:
        add_text(slide, rx, by, 1.15, 0.28, lbl, size=10.0, bold=(lbl == "100M ICG"), color=TEXT_MAIN)
        bw = max(0.25, (val / 5.60) * 3.55)
        bar = slide.shapes.add_shape(MSO_SHAPE.RECTANGLE, Inches(rx + 1.20), Inches(by + 0.04), Inches(bw), Inches(0.20))
        bar.fill.solid()
        bar.fill.fore_color.rgb = col
        bar.line.fill.background()
        bar.shadow.inherit = False
        add_text(slide, rx + 1.25 + bw, by, 1.10, 0.28, f"{val:.4f} mW", size=9.5, bold=(lbl == "100M ICG"), color=col)
        by += 0.36
    set_notes(slide, "Tổng hợp 5 kịch bản Genus 21.10 chuẩn Lab 01, nổi bật là 100 MHz ICG với 161 cell TLATNTSCAX*.")


def build_slide_20_innovus_flow(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 20, "Quy trình PnR 2-Corner MMMC trên Innovus 21.19 & Cấu hình FP6")

    steps = [
        ["1. MMMC 2 góc thật", "view_setup (Slow 0,9V/125°C + rc_worst) & view_hold (Fast 1,1V/0°C + rc_best), bật OCV + CPPR both + AAE SI-Aware."],
        ["2. Multi-Macro Floorplan", "2 Hard Macro sram_2k_macro (16.000 µm²) đặt đối xứng trên-trái / trên-phải kèm Halo 8 µm, chừa tâm cho CPU0/1 & soc_bus."],
        ["3. Power Planning (PDN)", "Core Rings M8/M9/M10/M11, vòng nguồn quanh 2 SRAM macro, Stripes M9/M10 và sroute -corePinTarget firstAfterRowEnd."],
        ["4. Placement & Pre-CTS", "Đặt cell chuẩn có nhận thức tắc nghẽn (place_opt_design): 21.911 placed, 0 unplaced, 0 overlap, Overflow 0,00% H/V."],
        ["5. Clock Tree (CCOpt)", "196 CLKBUFX* + 161 ICG (357 clock cells) cân bằng 4.894 sink (0 unconstrained), Global Skew 0,119 ns (Slow) / 0,046 ns (Fast)."],
        ["6. NanoRoute & Post-Route", "Định tuyến 11 lớp kim loại (auto Antenna + multiCut Via) và chạy optDesign -postRoute -setup / -hold."],
        ["7. Post-Route ECO (FP6)", "FP6 = Floorplan #6 (ICG 65%, Post-ECO): eco_fp6_golden.tcl vá -3 ps Setup & 1 Metal1 Spacing → chốt +0,034 ns / +0,142 ns, 0 DRC."],
    ]
    add_table_data(
        slide, MX, 1.15, CW, 5.55,
        [2.85, CW - 2.85],
        ["Giai đoạn Flow PnR", "Thông số triển khai & Kết quả đạt được"],
        steps,
        header_size=10.5, body_size=10.0,
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri == 6 else (WHITE if ri % 2 == 0 else ROW_ALT),
    )
    set_notes(slide, "Giải thích rõ 7 bước flow Innovus và định nghĩa FP6 = Floorplan #6 (ICG 65% Post-ECO).")


def build_slide_21_lab_stage_tables(prs: Presentation):
    """NEW SLIDE: Stage-by-stage Lab 03/04/05 audit tables for FP6_icg_u65."""
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 21, "Theo dõi Tiến độ Từng Chặng PnR & Clock DAG (Chuẩn Lab 03–05)")

    # Top table: Stage-by-stage timing/density/DRC progression (Lab 04 & Lab 05 style)
    stage_rows = [
        ["1. Floorplan & PDN", "—", "—", "—", "—", "0 PDN DRC", "2× SRAM Halo 8 µm; Overflow 0,00% H/V"],
        ["2. Pre-CTS Placement", "+0,013 / 0,000", "0 / 5.633", "Ideal Clock", "70,32%", "0 MaxCap/Tran", "checkPlace: 0 unplaced, 0 overlap"],
        ["3. Post-CTS (CCOpt)", "+0,041 / 0,000", "0 / 5.633", "-0,000 (1 path)", "73,19%", "0 MaxCap/Tran", "Skew 0,119 ns (Slow) / 0,046 ns (Fast)"],
        ["4. Post-Route (Pre-ECO)", "-0,003 / -0,003", "1 / 5.633", "+0,141 (0 fail)", "73,89%", "1 Metal1 DRC", "Lệch 3 ps Setup & 1 ParallelRunLength M1"],
        ["5. Sign-off (Post-ECO)", "+0,034 / 0,000", "0 / 5.633", "+0,142 (0 fail)", "74,08% (100%*)", "0 DRC/Ant/Conn", "eco_fp6_golden.tcl + FILL64..FILL1 sạch 100%"],
    ]
    add_table_data(
        slide, MX, 1.12, CW, 2.75,
        [2.20, 1.45, 1.10, 1.45, 1.35, 1.45, CW - 9.00],
        ["Chặng PnR (FP6_icg_u65)", "Setup WNS/TNS", "Fail Paths", "Hold WNS", "Density", "DRC / DRV", "Ghi chú thực nghiệm từ log vm1"],
        stage_rows,
        header_size=8.8, body_size=8.7,
        alignments=[PP_ALIGN.LEFT, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.LEFT],
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri == 4 else (AMBER_SOFT if ri == 3 else (WHITE if ri % 2 == 0 else ROW_ALT)),
    )

    # Bottom Left: Lab 04 Clock Tree / Skew Audit Table
    add_text(slide, MX, 4.08, 5.85, 0.30, "Kiểm kê Cây Xung nhịp CCOpt (Lab 04 — clock_trees.rpt)", size=12.5, bold=True, color=BLUE_NAVY)
    cts_rows = [
        ["Clock Buffers / Inverters", "196 Buffers · 0 Inverters (423,74 µm²)"],
        ["Integrated Clock Gates", "161 ICG TLATNTSCAX* (1.645,70 µm²)"],
        ["Tổng Clock Cells / Sinks", "357 cells · 4.894 sinks (0 unconstrained)"],
        ["Slow Setup Late (0,9V/125°C)", "Min 0,859 · Max 0,978 · Skew = 0,119 ns"],
        ["Fast Hold Early (1,1V/0°C)", "Min 0,097 · Max 0,144 · Skew = 0,046 ns"],
    ]
    add_table_data(
        slide, MX, 4.42, 5.85, 2.38,
        [2.35, 3.50],
        ["Hạng mục Clock DAG", "Giá trị đo từ báo cáo gốc"],
        cts_rows,
        header_size=8.8, body_size=8.7,
    )

    # Bottom Right: Lab 05 Clean Layout Audit Table
    rx = MX + 6.18
    rw = 5.85
    add_text(slide, rx, 4.08, rw, 0.30, "Bảng Sạch Lỗi Layout (Lab 05 — Clean Layout Audit)", size=12.5, bold=True, color=BLUE_NAVY)
    clean_rows = [
        ["Placement (checkPlace)", "21.911 placed · 0 unplaced · 0 overlap", "PASS"],
        ["Early Global Route Overflow", "0,00% H + 0,00% V (11 lớp M1–M11)", "PASS"],
        ["Geometry DRC (drc_fixed.rpt)", "1 vi phạm M1 (Pre-ECO) → 0 vi phạm", "PASS"],
        ["Connectivity (all/reg/PG)", "0 opens · 0 shorts · 0 warnings", "PASS"],
        ["Process Antenna (PAE)", "No Violations Found (0 vi phạm)", "PASS"],
    ]
    add_table_data(
        slide, rx, 4.42, rw, 2.38,
        [2.35, 2.75, 0.75],
        ["Hạng mục kiểm định", "Kết quả đo FP6_icg_u65", "TT"],
        clean_rows,
        header_size=8.8, body_size=8.7,
        alignments=[PP_ALIGN.LEFT, PP_ALIGN.LEFT, PP_ALIGN.CENTER],
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri == 2 else (WHITE if ri % 2 == 0 else ROW_ALT),
    )
    set_notes(slide, "Toàn bộ bảng theo dõi tiến độ từng chặng PnR, Clock DAG (Lab 04) và Clean Layout Audit (Lab 05) trích từ log thật trên vm1.")


def build_slide_22_vm1_fp6_logs(prs: Presentation):
    build_single_image_slide(
        prs, 22,
        "Bằng chứng Thực nghiệm Server vm1: Log Sign-off FP6_icg_u65",
        "vm1_fp6_signoff_logs.png",
        "Trích xuất trực tiếp từ báo cáo gốc trên server vm1: ",
        "Genus ICG (161 cells, 4.611/4.892 FFs = 94,26%) · Innovus Setup (+0,034 ns, 0 fail) & Hold (+0,142 ns, 0 fail) · DRC/Antenna/Connectivity = 0 · Power 1,6679 mW (Tempus 0,8996 mW).",
        "Slide ảnh log sign-off thực tế từ vm1 cho bản chốt FP6_icg_u65.",
    )


def build_slide_23_fp6_modules(prs: Presentation):
    """Enhanced with exact DEF-verified color legend for every module!"""
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 23, "Innovus GUI (FP6 — ICG 65%): Phân vùng Module & Chú thích Màu khối")

    add_picture_fit(slide, resolve_asset("fp6_modules_pure.png"), MX, 1.08, CW, 4.82, border=True)

    # Crisp 2-row color legend directly below image (verified from FP6 DEF centroids!)
    add_color_legend_row(
        slide, MX, 6.02, CW,
        [
            (SW_PINK_MACRO, "Hồng/Xám (Trên): 2× SRAM Macro"),
            (SW_CYAN, "Cyan (Dưới-trái): u_cpu0 (1.611)"),
            (SW_YELLOW, "Vàng (Giữa-dưới): u_cpu1 (1.638)"),
            (SW_GREEN, "Xanh lá (Dưới-phải): Mini-NPU (3.293)"),
        ],
        font_size=8.6,
    )
    add_color_legend_row(
        slide, MX, 6.32, CW,
        [
            (SW_RED, "Đỏ (Giữa-trên): u_dma (291)"),
            (SW_MAGENTA, "Tím (Dưới DMA): u_bus (110)"),
            (SW_ORANGE, "Cam (Giữa 2 SRAM): u_sysctrl (269)"),
            (SW_BLUE, "Xanh đậm: Ngoại vi & StdCells"),
        ],
        font_size=8.6,
    )
    add_text(
        slide, MX, 6.62, CW, 0.28,
        "Vị trí các khối được đối chiếu chính xác theo tọa độ tâm trong outputs/area_sweep/FP6_icg_u65/soc_top_final.def (Die 135.382,4 µm², Halo SRAM 8 µm).",
        size=8.8, italic=True, color=TEXT_MUTED,
    )
    set_notes(slide, "Ảnh chụp GUI Innovus chế độ Module View cho FP6 kèm bảng chú thích màu khối xác thực từ tệp DEF.")


def build_slide_24_fp6_clock(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 24, "Innovus GUI (FP6 — ICG 65%): Mạng Clock Tree & 161 ô ICG")
    add_picture_fit(slide, resolve_asset("fp6_icg_clock_pure.png"), MX, 1.08, CW, 4.95, border=True)
    add_color_legend_row(
        slide, MX, 6.14, CW,
        [
            (SW_CYAN, "Dây Cyan: Nhánh Clock Tree 100 MHz (196 buffers)"),
            (SW_YELLOW, "Điểm Vàng: 161 ô ICG (TLATNTSCAX*) khóa 94,26% FFs"),
            (SW_PINK_MACRO, "Hồng/Xám: 2× Hard Macro SRAM (4 KB I + 4 KB D)"),
        ],
        font_size=8.8,
    )
    add_text(
        slide, MX, 6.48, CW, 0.36,
        "Phân bố cây xung nhịp đồng bộ 100 MHz qua 161 ô ICG giúp cắt giảm -70,02% công suất Genus và -49,0% tổng công suất hậu định tuyến Innovus.",
        size=9.5, italic=True, color=TEXT_MUTED,
    )
    set_notes(slide, "Ảnh chụp GUI Innovus làm nổi bật mạng Clock Tree (Cyan) và 161 cell ICG (Vàng).")


def build_slide_25_fp6_ctd(prs: Presentation):
    build_single_image_slide(
        prs, 25,
        "Innovus GUI (FP6 — ICG 65%): CCOpt Clock Tree Debugger",
        "fp6_ctd_split.png",
        "Phân tích hình học cây đồng hồ (ctd_win) song song với Die FP6: ",
        "Điểm xanh lục (ICG) · Tam giác vàng (Buffers) · Điểm đỏ (4.894 Sinks) — đạt Global Skew 0,119 ns (Slow) và 0,046 ns (Fast), 0 unconstrained sinks.",
        "Ảnh chụp Clock Tree Debugger của CCOpt cho FP6_icg_u65.",
    )


def build_slide_26_fp6_routing(prs: Presentation):
    """Enhanced with Metal Layer color legend!"""
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 26, "Innovus GUI (FP6 — ICG 65%): Layout Signoff Hoàn chỉnh (0 DRC)")
    add_picture_fit(slide, resolve_asset("fp6_routing_hero.png"), MX, 1.08, CW, 4.82, border=True)
    add_color_legend_row(
        slide, MX, 6.02, CW,
        [
            (SW_BLUE, "M1 (Xanh dương)"),
            (SW_RED, "M2 (Đỏ)"),
            (SW_GREEN, "M3 (Xanh lá)"),
            (SW_YELLOW, "M4 (Vàng)"),
            (SW_BROWN, "M5 (Nâu)"),
            (SW_ORANGE, "M6 (Cam)"),
            (SW_MAGENTA, "M7 (Tím)"),
            (SW_CYAN, "M8 (Cyan)"),
        ],
        font_size=8.2,
    )
    add_bullets(
        slide, MX, 6.34, CW, 0.54,
        [
            ("Layout cuối sau Post-Route ECO & Filler (FILL64..FILL1): ", "Định tuyến tập trung gọn ở tầng thấp/trung (M1–M6), hầu như không leo dày M7/M8; Wirelength 461,3 mm; Setup +0,034 ns, Hold +0,142 ns, 0 DRC/Ant/Conn."),
        ],
        size=10.2, space_after=0.0,
    )
    set_notes(slide, "Ảnh chụp toàn cảnh layout Signoff FP6 kèm chú thích màu các lớp kim loại M1–M8 của Innovus.")


def build_slide_27_faraday_7pts(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 27, "Khảo sát Đánh đổi PPA Chuẩn Faraday: 7 Điểm (FP1 → FP6) @ 100 MHz")

    faraday_rows = [
        ["FP1 (Base)", "0,50", "189.214,3", "56,19%", "535.005", "-0,982 / -1,897", "+0,174", "0,109", "3,2260", "2 / 0 / 0", "PARTIAL (~91,1 MHz)"],
        ["Base55 (Ref)", "0,55", "173.208,0", "62,25%", "552.093", "-0,441 / -1,210", "+0,186", "0,120", "3,2675", "0 / 0 / 0", "PARTIAL (~95,8 MHz)"],
        ["FP2 (Base)", "0,60", "159.752,0", "67,77%", "549.480", "-0,016 / -0,016", "+0,155", "0,103", "3,2339", "0 / 0 / 0", "Sweet Spot (~99,8 MHz)"],
        ["FP3 (Base)", "0,70", "138.614,7", "78,77%", "537.808", "-0,044 / -0,081", "+0,145", "0,108", "3,2168", "0 / 0 / 0", "Sweet Spot (-20% Die)"],
        ["FP4 (Base)", "0,78", "125.530,8", "90,88%", "737.155", "-9,708 / -542,1", "-0,610", "0,800", "3,5769", "1 / 0 / 0", "FAIL (Density Wall)"],
        ["FP5 (Base)", "0,85", "116.051,4", "91,56%", "710.623", "-24,71 / -8278", "-0,091", "1,188", "3,5406", "0 / 0 / 0", "FAIL (Collapse)"],
        ["FP6 (ICG*)", "0,65", "135.382,4", "73,40%", "461.309", "+0,034 / 0,000", "+0,142", "0,119", "1,6679", "0 / 0 / 0", "MET 100 MHz (-49% Pwr)"],
    ]
    def row_bg(ri, r):
        if ri in (4, 5):
            return RED_SOFT
        if ri == 6:
            return GREEN_SOFT
        return WHITE if ri % 2 == 0 else ROW_ALT

    add_table_data(
        slide, MX, 1.15, CW, 4.05,
        [1.10, 0.55, 1.05, 0.80, 0.90, 1.35, 0.78, 0.68, 0.95, 0.85, CW - 9.01],
        ["Kịch bản", "Util", "Die (µm²)", "Dens.", "Wire (µm)", "Setup WNS/TNS", "Hold", "Skew", "Power (mW)", "DRC/A/C", "Đánh giá thực tế"],
        faraday_rows,
        header_size=8.8, body_size=8.8,
        alignments=[PP_ALIGN.LEFT, PP_ALIGN.CENTER, PP_ALIGN.RIGHT, PP_ALIGN.CENTER, PP_ALIGN.RIGHT, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.RIGHT, PP_ALIGN.CENTER, PP_ALIGN.LEFT],
        row_bg_fn=row_bg,
    )

    add_bullets(
        slide, MX, 5.38, CW, 1.45,
        [
            ("Vùng Sweet Spot (FP2 60% – FP3 70%): ", "Rút ngắn quãng nối CPU0/CPU1/SRAM kéo WNS từ -0,982 ns về -0,016 ns, công suất đáy Baseline 3,2168 mW."),
            ("Điểm tối ưu toàn cục FP6 (Floorplan #6 — ICG 65%, Post-ECO): ", "Giảm -21,8% Die (135.382,4 µm² vs Base55), dây ngắn nhất 461,3 mm (-16,4%), cắt -49,0% Power xuống 1,6679 mW, 0 DRC & 0 MaxCap."),
        ],
        size=10.8, space_after=5.0,
    )
    set_notes(slide, "Bảng 7 điểm Faraday trích trực tiếp từ log Innovus 21.19 OCV+CPPR tại 100 MHz.")


def build_slide_28_compare_density_wall(prs: Presentation):
    """Enhanced with Metal Layer color legend highlighting M6/M7/M8 detour explosion in FP4!"""
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 28, "So sánh Trực quan Density Wall & Mật độ Dây: FP4 vs FP6")

    col_w = 5.82
    rx = MX + col_w + 0.39

    add_text(slide, MX, 1.08, col_w, 0.30, "FP4 (Util 78% — Mật độ 90,88%: Bức tường Density Wall)", size=12.0, bold=True, color=RED_TEXT)
    add_picture_fit(slide, resolve_asset("fp4_density_wall.png"), MX, 1.42, col_w, 3.85, border=True)
    add_bullets(
        slide, MX, 5.36, col_w, 1.05,
        [
            ("Bùng nổ dây tầng cao (M6 Cam · M7 Tím · M8 Cyan): ", "Dây leo dày lên M6..M11 (tổng 737,2 mm, +37,1%), Switching Power tăng +29,9% (3,5769 mW)."),
            ("Sụp đổ Timing: ", "Skew vỡ 0,800 ns (7×), Setup -9,708 ns, Hold -0,610 ns, 1 DRC."),
        ],
        size=9.8, space_after=3.5,
    )

    add_text(slide, rx, 1.08, col_w, 0.30, "FP6 (ICG 65% — Mật độ 73,40%: Điểm Tối ưu Toàn cục)", size=12.0, bold=True, color=GREEN_TEXT)
    add_picture_fit(slide, resolve_asset("fp6_routing_hero.png"), rx, 1.42, col_w, 3.85, border=True)
    add_bullets(
        slide, rx, 5.36, col_w, 1.05,
        [
            ("Định tuyến gọn tầng thấp/trung (M1–M6): ", "Hầu như không có mảng Tím M7 / Cyan M8; Wirelength ngắn nhất 461,3 mm (-16,4%), Power giảm -49,0% (1,6679 mW)."),
            ("Đóng sạch Signoff: ", "Skew 0,119 ns, Setup +0,034 ns, Hold +0,142 ns, 0 DRC / 0 Ant / 0 Conn."),
        ],
        size=9.8, space_after=3.5,
    )

    # Bottom shared metal layer color swatch bar
    add_rule(slide, MX, 6.48, CW, 0.008, RULE_LIGHT)
    add_color_legend_row(
        slide, MX, 6.56, CW,
        [
            (SW_BLUE, "M1 Xanh dương"),
            (SW_RED, "M2 Đỏ"),
            (SW_GREEN, "M3 Xanh lá"),
            (SW_YELLOW, "M4 Vàng"),
            (SW_BROWN, "M5 Nâu"),
            (SW_ORANGE, "M6 Cam (Cao)"),
            (SW_MAGENTA, "M7 Tím (Nghẽn)"),
            (SW_CYAN, "M8 Cyan (Nghẽn)"),
        ],
        font_size=7.9,
    )
    set_notes(slide, "Slide so sánh 2 ảnh lớn song song giữa FP4 Density Wall và FP6 kèm bảng chú thích màu lớp kim loại.")


def build_slide_29_ppa_synthesis(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 29, "Tổng hợp Tối ưu hóa PPA: Power — Performance — Area (FP6 vs Base55)")

    pw = 3.78
    gap = 0.345
    pillars = [
        (
            "P — POWER (CÔNG SUẤT)",
            "-49,0% Post-Route",
            GREEN_TEXT,
            [
                ("Genus Synthesis: ", "2,1639 → 0,6488 mW (-70,02%) nhờ 161 ô ICG (TLATNTSCAX*) khóa 94,26% FFs (tiết kiệm 78,88% toggle)."),
                ("Innovus & Voltus Static: ", "3,2675 → 1,6679 mW (-49,0%, vectorless): Internal 57,8%, Switching 41,9%, Leakage 5,89 µW (0,35%)."),
                ("Tempus Activity Prop.: ", "3,5604 → 0,8996 mW (-74,7%), Combinational giảm 3,63× khi lan truyền xác suất qua ICG."),
                ("Mức RTL (Mini-NPU): ", "Operand Isolation chặn chuyển mạch bộ nhân 8×8 trên 16 PE khi nhàn rỗi."),
            ],
        ),
        (
            "P — PERFORMANCE (HIỆU NĂNG)",
            "100 MHz (2× Chuẩn)",
            BLUE_ACCENT,
            [
                ("Timing Closure 100%: ", "FP6 đóng sạch Setup WNS = +0,034 ns (0/5.633 fail) & Hold WNS = +0,142 ns (0/5.633 fail) dưới 2-Corner OCV+CPPR."),
                ("Biên độ tần số cao: ", "Đạt gấp đôi chuẩn 50 MHz; Genus Fmax tổng hợp đạt 250 MHz (+0,0001 ns); Tempus 2-View độc lập ~99,3 MHz."),
                ("Cây xung nhịp cân bằng: ", "CCOpt Global Skew 0,119 ns (Slow) / 0,046 ns (Fast) trên 4.894 sink (0 unconstrained)."),
                ("Hiệu năng hệ thống: ", "Dual-Core CPI = 2,92 (942 lệnh / 2.753 cyc) + Mini-NPU 64 phép MAC trong 10 chu kỳ."),
            ],
        ),
        (
            "A — AREA (DIỆN TÍCH)",
            "-21,8% Die Area",
            BLUE_NAVY,
            [
                ("Die Area gọn hơn 21,8%: ", "Thu gọn từ 173.208,0 µm² (Base55) xuống 135.382,4 µm² (FP6) dù tích hợp 2 lõi RV32I + 2 Hard Macro SRAM (16.000 µm²)."),
                ("Genus Cell Area (-9,53%): ", "81.852 → 74.051 µm² do thay feedback mux 2:1 trên thanh ghi 32-bit bằng 1 cell ICG; ALU Unified Shifter giảm -27,7%."),
                ("Đúng vùng Sweet Spot: ", "Mật độ logic thực 73,40% (100% kèm Filler), tránh hoàn toàn bức tường Density Wall >90% của FP4/FP5."),
                ("Wirelength ngắn nhất: ", "461,3 mm (-16,4% vs Base55 552,1 mm), sạch 0 DRC / 0 Antenna / 0 Connectivity / 0 MaxCap."),
            ],
        ),
    ]

    for i, (ptitle, kpi, col, items) in enumerate(pillars):
        px = MX + i * (pw + gap)
        add_text(slide, px, 1.12, pw, 0.28, ptitle, size=11.0, bold=True, color=TEXT_MUTED)
        add_text(slide, px, 1.40, pw, 0.44, kpi, size=20.0, bold=True, color=col)
        add_rule(slide, px, 1.92, pw, 0.025, col)
        add_bullets(slide, px, 2.08, pw, 4.70, items, size=10.3, space_after=7.0, line_spacing=1.18)
    set_notes(slide, "Tổng hợp toàn diện 3 trụ cột PPA (Power, Performance, Area).")


def build_slide_30_voltus_irdrop(prs: Presentation):
    """NEW SLIDE: Real Cadence Voltus 23.14 Static IR-Drop & RLRP Heatmaps for FP6_icg_u65!"""
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 30, "Phân tích Sụt áp Static IR-Drop & RLRP — Cadence Voltus 23.14 (FP6)")

    w3 = 3.84
    g3 = 0.255
    imgs = [
        ("voltus_fp6_vdd_ir.png", "(a) Bản đồ VDD Static IR Drop (0,900 V)", "Max Drop = 0,176 mV (0,020% VDD) · 0 vi phạm"),
        ("voltus_fp6_vss_bounce.png", "(b) Bản đồ VSS Ground Bounce (0,000 V)", "Max Bounce = 0,199 mV (Avg 0,139 mV) · 0 vi phạm"),
        ("voltus_fp6_vdd_rlrp.png", "(c) Trở kháng lưới nguồn VDD RLRP (Ω)", "Min 1,36 Ω · Avg 6,17 Ω · Max 11,11 Ω (dưới Stripes)"),
    ]
    for i, (iname, head, cap) in enumerate(imgs):
        x = MX + i * (w3 + g3)
        add_text(slide, x, 1.08, w3, 0.28, head, size=10.0, bold=True, color=BLUE_NAVY, align=PP_ALIGN.CENTER)
        add_picture_fit(slide, resolve_asset(iname), x, 1.38, w3, 3.25, border=True)
        add_text(slide, x, 4.68, w3, 0.30, cap, size=8.8, bold=True, color=GREEN_TEXT, align=PP_ALIGN.CENTER)

    add_rule(slide, MX, 5.08, CW, 0.012, BLUE_ACCENT)
    add_bullets(
        slide, MX, 5.20, CW, 1.65,
        [
            ("Khắc phục thiếu thư viện .cl bằng Voltus standalone (scripts/run_voltus_standalone.tcl): ", "Tự sinh thư viện PGV techonly.cl (169 views) trực tiếp từ gpdk045_v_6_0/qrc/typical/qrcTechFile, đặt 4 nguồn áp Metal11 đúng tâm góc vòng nguồn từ DEF, chạy static rail -accuracy hd @ VDD = 0,9 V (ngưỡng 5% = 45 mV, α = 0,20)."),
            ("Kết quả Sign-off (0 Errors, 0 Warnings): ", "Total Power 1,6679 mW (1,853 mA, 22.077 taps) · VDD Drop max 0,176 mV · VSS Bounce max 0,199 mV · Effective Drop (VDD+VSS) max 0,384 mV (0,043% VDD) · 0 Disconnected/Floating Instances · 0 IR/EM Violations."),
            ("Ghi chú trung thực: ", "techonly.cl mô hình hóa lưới PDN và tọa độ pin theo LEF + QRC techfile (chưa thay thế mô hình SPICE nội cell từ xưởng đúc thương mại)."),
        ],
        size=9.9, space_after=4.5, line_spacing=1.15,
    )
    set_notes(slide, "Bằng chứng thật từ Cadence Voltus 23.14 vừa chạy trên vm1 (09/12/2026): đóng hoàn toàn Tiêu chí #9 Static IR-Drop giống chuẩn Lab 06 Accelerator.")


def build_slide_31_tempus_transparency(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 31, "Kiểm định STA Độc lập Tempus 23.14 & Minh bạch Giới hạn PDK")

    tempus_rows = [
        ["Base55 (55%)", "Nominal (1,00 / 1,00, SI-Aware)", "-1,279 / -2,877 ns (9)", "-0,007 / -0,026 ns (8)", "3,5604 mW"],
        ["Base55 (55%)", "Intra-Corner OCV (±5%, SI-Aware)", "-1,875 / -11,237 ns (24)", "-0,031 / -1,244 ns (120)", "3,5604 mW"],
        ["FP6 ICG (65%)", "Nominal (1,00 / 1,00, SI-Aware)", "-0,071 / -0,156 ns (4)", "-0,016 / -0,125 ns (38)", "0,8996 mW (-74,7%)"],
        ["FP6 ICG (65%)", "Intra-Corner OCV (±5%, SI-Aware)", "-0,606 / -4,160 ns (13)", "-0,043 / -3,124 ns (315)", "0,8996 mW (-74,7%)"],
    ]
    add_table_data(
        slide, MX, 1.15, CW, 2.30,
        [1.75, 3.15, 2.35, 2.35, CW - 9.60],
        ["Thiết kế", "Chế độ Tempus 2-View MMMC", "Setup WNS / TNS (Paths)", "Hold WNS / THS (Paths)", "Power (view_setup)"],
        tempus_rows,
        header_size=9.8, body_size=9.5,
        alignments=[PP_ALIGN.LEFT, PP_ALIGN.LEFT, PP_ALIGN.CENTER, PP_ALIGN.CENTER, PP_ALIGN.RIGHT],
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri == 2 else (WHITE if ri % 2 == 0 else ROW_ALT),
    )

    add_text(slide, MX, 3.65, CW, 0.32, "Giải trình Chênh lệch Innovus–Tempus & Minh bạch Kit GPDK 45nm", size=14.0, bold=True, color=BLUE_NAVY)
    add_rule(slide, MX, 4.02, CW, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, MX, 4.16, CW, 2.70,
        [
            ("Chênh Timing (+0,034 → -0,071 ns Setup): ", "Datapath Tempus (9,785 ns) nhanh hơn Innovus (9,801 ns) 16 ps; lệch do CCOpt update_io_latency bù Source Insertion Delay bất đối xứng (0,371 / 0,676 ns) vs SDC 0,500 ns đối xứng (Fmax độc lập ~99,3 MHz). Chuyển sang 2-View MMMC xóa sạch ~300 ps lỗi Hold giả."),
            ("Chênh Power (1,6679 vs 0,8996 mW): ", "Innovus/Voltus đặt cứng Seq Activity = 0.20 (mốc bảo thủ worst-case), còn Tempus lan truyền xác suất qua 161 ICG giúp Combinational giảm 3,63× (0,7590 → 0,2090 mW)."),
            ("Minh bạch DRV & Kit GPDK45: ", "Còn 42 net datapath vượt max_tran 280 ps (giảm 68% vs Base55 132 net; 0 MaxCap, 0 clock_max_tran); 109.790 cảnh báo *W,SDFNSB do stdcell.v thiếu specify (kết hợp Zero-Delay GLS + LEC 3/3 + STA); Voltus IR-Drop đã đóng sạch bằng techonly.cl."),
        ],
        size=10.8, space_after=6.5,
    )
    set_notes(slide, "Trình bày trung thực đối chiếu Innovus–Tempus, cập nhật Voltus đã hoàn tất bằng techonly.cl.")


def build_slide_32_vm1_tempus_voltus_logs(prs: Presentation):
    """NEW SLIDE: Verbatim Tempus 23.14, Voltus 23.14 & constraint_violators (#5 PARTIAL) logs from vm1."""
    build_single_image_slide(
        prs, 32,
        "Bằng chứng Thực nghiệm Server vm1: Log Tempus, Voltus & Max-Tran (#5)",
        "vm1_tempus_voltus_drv_logs.png",
        "Đối chứng trực tiếp từ Tempus 23.14, Voltus 23.14 & constraint_violators.rpt: ",
        "Voltus đóng sạch 0 vi phạm (VDD 0,176/0,185 mV, VSS 0,199 mV, RLRP max 11,105 Ω); mục #5 là PARTIAL do 42 net datapath NAND4X*/AOI22X* vượt 0,280 ns sau SI-Aware Post-Route (0 max_cap, 0 clock_max_tran, Setup/Hold đều PASS).",
        "Slide log thực tế Tempus 23.14 MMMC, Voltus 23.14 Static IR-Drop và giải phẫu nguyên nhân mục #5 PARTIAL.",
    )


def build_slide_33_tapeout_checklist(prs: Presentation):
    """Lab 06 Standard — 10 Golden Criteria Tapeout Sign-off Checklist!"""
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 33, "Bảng Kiểm duyệt 10 Tiêu Chí Vàng Signoff Tapeout (Chuẩn Lab 06)")

    chk_rows = [
        ["1", "Placement Legalization", "0 unplaced, 0 overlap", "21.911 placed (359 fixed), 0 unplaced, 0 overlap (Density 74,08% / 100% Filler)", "PASSED"],
        ["2", "Clock Skew sau CTS", "Cân bằng đa góc PVT", "0,119 ns (Slow) · 0,046 ns (Fast), 4.894 sinks (0 unconstrained), 196 buf + 161 ICG", "PASSED"],
        ["3", "Setup Timing (100 MHz)", "WNS ≥ 0,000 ns (2× chuẩn)", "Innovus 2-Corner: WNS = +0,034 ns, TNS = 0,000 ns (0/5.633). Tempus: -0,071 ns (~99,3 MHz)", "PASSED*"],
        ["4", "Hold Timing (Fast 0°C)", "WNS ≥ 0,000 ns", "Innovus 2-Corner: WNS = +0,142 ns, TNS = 0,000 ns (0/5.633 paths fail)", "PASSED"],
        ["5", "Design Rule Violations", "0 max_cap / max_tran", "0 max_cap · 0 max_length · 0 clock_max_tran · 42 net datapath > 280 ps (-68% vs Base55)", "PARTIAL"],
        ["6", "Geometry DRC", "0 short, 0 spacing", "0 violations (verify_drc sau eco_fp6_golden.tcl vá 1 lỗi ParallelRunLength M1)", "PASSED"],
        ["7", "Connectivity / LVS", "0 opens, 0 dangling", "Found no problems or warnings (verifyConnectivity -type all)", "PASSED"],
        ["8", "Process Antenna (PAE)", "0 violations", "No Violations Found (verifyProcessAntenna)", "PASSED"],
        ["9", "Static IR Drop (Voltus)", "< 5% VDD (< 45 mV)", "VDD max 0,176 mV · VSS max 0,199 mV · Eff 0,384 mV · RLRP max 11,11 Ω (techonly.cl, 0 lỗi)", "PASSED"],
        ["10", "GDSII, Netlist & LEC", "Hợp lệ, 0 Non-Eq", "soc_top.gds (30 MB, GDSII v3) + soc_top_final_pr.v (4,0 MB) + LEC 4.931/4.931 EQ + GLS PASS", "PASSED"],
    ]
    def row_bg(ri, r):
        if r[-1] == "PARTIAL":
            return AMBER_SOFT
        if ri in (8, 9):
            return GREEN_SOFT
        return WHITE if ri % 2 == 0 else ROW_ALT

    add_table_data(
        slide, MX, 1.12, CW, 5.55,
        [0.45, 2.15, 2.05, CW - 5.65, 1.00],
        ["#", "Tiêu chí kiểm định", "Tiêu chuẩn", "Kết quả đo thực tế trên FP6_icg_u65 (Log server vm1)", "Đánh giá"],
        chk_rows,
        header_size=9.2, body_size=8.6,
        alignments=[PP_ALIGN.CENTER, PP_ALIGN.LEFT, PP_ALIGN.LEFT, PP_ALIGN.LEFT, PP_ALIGN.CENTER],
        row_bg_fn=row_bg,
    )
    set_notes(slide, "Bảng kiểm duyệt 10 Tiêu Chí Vàng Signoff Tapeout theo đúng form chuẩn Lab 06 (đã đóng cả Tiêu chí #9 Voltus IR Drop).")


def build_slide_34_log_crossref(prs: Presentation):
    """Log Evidence Cross-Reference Table & Deliverable SHA-256 Checksums."""
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 34, "Tổng hợp Đối chứng File Log Thực nghiệm (vm1/vm2) & SHA-256")

    log_rows = [
        ["RTL Lint & Xcelium RTL", "vm1: reports/sim/tb_soc_{full,bootloader}_rtl.log", "0 lint err/warn · PASS 2/2 (CPI=2,92; NAK→EOT)"],
        ["UVM-1.1d & Coverage", "vm2: ~/RV32I/uvm/sim/cov/cov_summary.rpt", "6/6 PASS · Total 92,57% · SVA 11/11 · 8 CG 98,29%"],
        ["Genus Synthesis (ICG)", "vm1: reports/syn/run_100.0MHz_icg/{qor,clock_gating}.rpt", "74.051 µm² (-9,53%) · 0,6488 mW (-70,02%) · 161 ICG"],
        ["Conformal LEC (3/3)", "vm1: reports/lec/lec_rtl2{syn,pnr,fp6_icg}.log", "4.932 / 4.932 / 4.931 EQ · 0 Non-Equivalent"],
        ["Post-PnR GLS (3/3)", "vm1: reports/sim/tb_soc_*_pnr.log", "PASS 3/3 (Base55 full/boot + FP6 161 ICG, 30.205 ns)"],
        ["Innovus FP6 Sign-off", "vm1: reports/pnr/area_sweep/FP6_icg_u65/signoff/*", "WNS +0,034/+0,142 ns · 0 DRC/Ant/Conn · 1,6679 mW"],
        ["Faraday 7 Điểm PPA", "vm1: reports/pnr/area_ppa_tradeoff_100mhz.md", "FP1(50%)..FP5(85%) + FP6(ICG 65%): Die 135.382 µm²"],
        ["Tempus 2-View MMMC", "vm1: reports/pnr/area_sweep/FP6_icg_u65/tempus_nominal/*", "Nominal -0,071/-0,016 ns (~99,3 MHz) · 0,8996 mW"],
        ["Voltus Static IR-Drop", "vm1: reports/pnr/area_sweep/FP6_icg_u65/voltus/rail/*", "VDD 0,176 mV · VSS 0,199 mV · RLRP 11,11 Ω · 0 lỗi"],
    ]
    add_table_data(
        slide, MX, 1.12, CW, 4.15,
        [2.05, 4.75, CW - 6.80],
        ["Hạng mục báo cáo", "Đường dẫn File Log gốc (Đối chứng trực tiếp)", "Giá trị xác thực từ Log"],
        log_rows,
        header_size=9.2, body_size=8.6,
        row_bg_fn=lambda ri, r: GREEN_SOFT if ri in (1, 5, 8) else (WHITE if ri % 2 == 0 else ROW_ALT),
    )

    # Bottom: Deliverable SHA-256 verification box (Lab 06 style)
    add_block(
        slide, MX, 5.42, CW, 1.38,
        "Xác thực Mã băm SHA-256 Gói Bàn giao FP6_icg_u65 (outputs/area_sweep/FP6_icg_u65/ trên vm1)",
        "• soc_top.gds (30.608.042 B, GDSII v3 header 0006 0002 0003):  45f07e0ebde06216...bbab1bdae2\n"
        "• soc_top.spef (34 MB, 123.248 coupling caps):                 aacd7e02ed3e95ae...7b00afe6cf7a\n"
        "• soc_top_final_pr.v (4,0 MB, gồm Filler) / soc_top_pnr_lec.v: e77f3781dfbc5cbf...  |  b61c8f2bf9b2a197...",
        fill_color=BLUE_SOFT, border_color=BLUE_NAVY, title_color=BLUE_NAVY, title_size=9.5, sub_size=8.4,
    )
    set_notes(slide, "Bảng tra cứu chéo toàn bộ đường dẫn log gốc trên vm1/vm2 kèm SHA-256 của 4 file deliverable chính.")


def build_slide_35_vm1_faraday_sha256_logs(prs: Presentation):
    """NEW SLIDE: Verbatim Faraday 7-point sweep, FP6 checkPlace/congestion/CTS & SHA-256 logs from vm1."""
    build_single_image_slide(
        prs, 35,
        "Bằng chứng Thực nghiệm Server vm1: Log Faraday 7 Điểm, Placement & SHA-256",
        "vm1_faraday_sha256_logs.png",
        "Trích xuất nguyên văn từ server vm1: ",
        "Chứng thực bức tường Density Wall ở FP4/FP5 (-9,708 / -24,708 ns), FP6 đóng Setup +0,034 ns (0 fail), checkPlace 21.084 cells (0 overlap, Overflow 0,00% H/V) và mã băm SHA-256 đầy đủ 64 ký tự của gói GDSII/SPEF/Netlist.",
        "Slide log thực tế Faraday 7 điểm, Placement/CTS và mã SHA-256 từ server vm1.",
    )


def build_slide_36_conclusion(prs: Presentation):
    slide = prs.slides.add_slide(prs.slide_layouts[0])
    add_title_and_footer(slide, 36, "Tổng kết, Hậu kiểm Độc lập 2 Vòng & Hướng Phát triển")

    add_text(slide, MX, 1.15, 5.85, 0.35, "1. Kết quả Chốt sổ & Hậu kiểm 2 Vòng", size=14.5, bold=True, color=BLUE_NAVY)
    add_rule(slide, MX, 1.54, 5.85, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, MX, 1.72, 5.85, 4.95,
        [
            ("Hoàn thiện Dual-Core SoC 16 RTL: ", "2× RV32I SMP, 2× SRAM Harvard, Bus 3-Master RR, DMA, Mini-NPU 4×4, Secure OTA Bootloader + HW CRC-32 & WDT (0 lint err/warn)."),
            ("Kiểm chứng DV + Formal đồng nhất 100%: ", "Xcelium RTL 2/2 PASS, UVM-1.1d 6/6 PASS (92,57% cov, 11/11 SVA, 0 mismatch), Conformal LEC 3/3 (0 Non-Eq), GLS 3/3 PASS."),
            ("Đột phá PPA & Sign-off trọn vẹn (FP6): ", "Setup +0,034 ns, Hold +0,142 ns, 0 DRC/Ant/Conn, giảm -21,8% Die và -49,0% Power (1,6679 mW), Voltus IR-Drop 0,176/0,199 mV (0 lỗi)."),
            ("Hậu kiểm độc lập (soc-post-run-audit): ", "Vòng 1 → Vòng 2 đóng sạch 0 [CRITICAL], đối chứng 100% file log & SHA-256 trực tiếp trên server vm1/vm2."),
        ],
        size=11.4, space_after=8.0,
    )

    rx = MX + 6.18
    add_text(slide, rx, 1.15, 5.85, 0.35, "2. Hướng Phát triển Tiếp theo", size=14.5, bold=True, color=BLUE_NAVY)
    add_rule(slide, rx, 1.54, 5.85, 0.015, BLUE_ACCENT)
    add_bullets(
        slide, rx, 1.72, 5.85, 3.60,
        [
            ("Tích hợp DFT Scan Chain & ATPG (kế thừa Lab 07): ", "Chèn chuỗi quét (Scan Insertion) trên Genus, Scan Reordering theo ScanDEF trên Innovus và sinh vector Stuck-At/Transition Fault bằng Cadence Modus cho 4.892 flip-flop."),
            ("Siết sạch DRV max_transition về 0: ", "Chạy vòng ECO cục bộ tối ưu riêng 42 net datapath > 280 ps và đồng bộ update_io_latency sau CTS giữa Innovus và Tempus."),
            ("Chuyển sang PDK thương mại đầy đủ: ", "Bổ sung mô hình SPICE nội cell (.cl), GDS stdcell/SRAM gốc và specify Verilog để chạy Dynamic IR-Drop, DRC/LVS foundry và SDF Timing GLS."),
        ],
        size=11.4, space_after=8.0,
    )

    add_rule(slide, rx, 5.65, 5.85, 0.012, RULE_LIGHT)
    add_text(
        slide, rx, 5.82, 5.85, 0.70,
        "Mã nguồn, Script & Báo cáo LaTeX công khai:\ngithub.com/TanDatUIT/RV32I-DualCore-SoC",
        size=11.5, bold=True, color=BLUE_ACCENT, line_spacing=1.25,
    )
    set_notes(slide, "Tổng kết đồ án CE434.R11 của Nhóm PDK và hướng phát triển DFT/PDK thương mại.")


def main():
    prs = load_base()
    build_slide_01_cover(prs)
    build_slide_02_agenda(prs)
    build_slide_03_requirements(prs)
    build_slide_04_vm1_workspace(prs)
    build_slide_05_architecture(prs)
    build_slide_06_microarch(prs)
    build_slide_07_soc_runtime_flow(prs)
    build_slide_08_mini_npu_detail(prs)
    build_slide_09_updateability(prs)
    build_slide_10_bonus_proof(prs)
    build_slide_11_dv_architecture(prs)
    build_slide_12_dv_cov_closure(prs)
    build_slide_13_vm2_uvm_logs(prs)
    build_slide_14_verification_summary(prs)
    build_slide_15_simvision_full(prs)
    build_slide_16_simvision_wdt(prs)
    build_slide_17_lec_gls(prs)
    build_slide_18_server_logs_lec(prs)
    build_slide_19_genus(prs)
    build_slide_20_innovus_flow(prs)
    build_slide_21_lab_stage_tables(prs)
    build_slide_22_vm1_fp6_logs(prs)
    build_slide_23_fp6_modules(prs)
    build_slide_24_fp6_clock(prs)
    build_slide_25_fp6_ctd(prs)
    build_slide_26_fp6_routing(prs)
    build_slide_27_faraday_7pts(prs)
    build_slide_28_compare_density_wall(prs)
    build_slide_29_ppa_synthesis(prs)
    build_slide_30_voltus_irdrop(prs)
    build_slide_31_tempus_transparency(prs)
    build_slide_32_vm1_tempus_voltus_logs(prs)
    build_slide_33_tapeout_checklist(prs)
    build_slide_34_log_crossref(prs)
    build_slide_35_vm1_faraday_sha256_logs(prs)
    build_slide_36_conclusion(prs)
    prs.save(str(OUTPUT_PPTX))
    print(f"[+] Built {OUTPUT_PPTX} ({len(prs.slides)} slides)")


if __name__ == "__main__":
    main()
