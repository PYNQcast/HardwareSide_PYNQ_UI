"""
text_overlay_driver.py  —  Driver for simplified overlay_v1_0 IP
16 text strings + 4 flat fill bars. No boxes — sprites handle framing.

Register map:
  Texts (16 x 0x40): 0x000 - 0x3FF
    +0x00 ctrl    {enabled(1), len[5:0]}
    +0x04 x       [10:0]
    +0x08 y       [10:0]
    +0x0C colour  [23:0]  RBG order
    +0x10..+0x2C  string (8 words x 4 chars = 32 chars max)

  Bars (4 x 0x20): 0x400 - 0x47F
    +0x00 ctrl    {enabled(1)}
    +0x04 x       [10:0]
    +0x08 y       [10:0]
    +0x0C w       total width [10:0]
    +0x10 h       height [10:0]
    +0x14 fill    colour [23:0]  RBG order
    +0x18 amount  0-1023  (1023 = 100% full)

  Font BRAM: 0x600
    96 chars x 16 bytes, one byte per 32-bit word
    Font byte N at AXI address 0x600 + N*4

Icon tags (inline in any text string):
  [H] heart   [S] skull   [X] cross   [T] tick
  [U] up      [D] down    [L] left    [R] right
  [W] warning [B] bolt    [K] key     [M] crosshair

Usage:
  ov = TextOverlayDriver(base_address=0x43C00000)
  ov.load_font()

  ov.draw_text(0, x=100, y=50, text='PATHOGEN', colour=(220, 60, 60))
  ov.draw_text(1, x=100, y=70, text='[H] HEALTH 80%', colour=(80, 220, 80))

  ov.draw_bar(0, x=100, y=90, w=200, h=8, fill=(80, 220, 80), amount=80)
  ov.set_bar_amount(0, 45)   # update fill without redrawing
"""

from pynq import MMIO


class TextOverlayDriver:

    NUM_TEXTS    = 16
    NUM_BARS     = 4
    MAX_TEXT_LEN = 32
    FONT_CHARS   = 96
    FONT_H       = 16

    TXT_BASE   = 0x000
    TXT_STRIDE = 0x040
    BAR_BASE   = 0x400
    BAR_STRIDE = 0x020
    FONT_BASE  = 0x600

    TXT_CTRL   = 0x00
    TXT_X      = 0x04
    TXT_Y      = 0x08
    TXT_COLOUR = 0x0C
    TXT_STR    = 0x10

    BAR_CTRL   = 0x00
    BAR_X      = 0x04
    BAR_Y      = 0x08
    BAR_W      = 0x0C
    BAR_H      = 0x10
    BAR_FILL   = 0x14
    BAR_AMOUNT = 0x18

    DEFAULT_BASE  = 0x43C00000
    DEFAULT_RANGE = 0x10000
    DEFAULT_FONT  = '/home/xilinx/jupyter_notebooks/font_8x16.bin'

    ICONS = {
        '[H]': 0x60, '[S]': 0x61, '[X]': 0x62, '[T]': 0x63,
        '[U]': 0x64, '[D]': 0x65, '[L]': 0x66, '[R]': 0x67,
        '[W]': 0x68, '[B]': 0x69, '[K]': 0x6A, '[M]': 0x6B,
    }

    def __init__(self, base_address=DEFAULT_BASE, address_range=DEFAULT_RANGE):
        self._mmio  = MMIO(base_address, address_range)
        self._texts = [None] * self.NUM_TEXTS
        self._bars  = [None] * self.NUM_BARS
        print(f'TextOverlayDriver ready at 0x{base_address:08X}')

    # ──────────────────────────────────────────
    # Text API
    # ──────────────────────────────────────────

    def draw_text(self, id, x, y, text, colour=(255, 255, 255)):
        """
        Draw a text string at absolute screen position (x, y).
        Supports icon tags: '[H] HEALTH 80%'
        """
        self._chk_txt(id)
        raw  = self._expand_icons(str(text))[:self.MAX_TEXT_LEN]
        slen = len(raw)
        base = self.TXT_BASE + id * self.TXT_STRIDE

        self._mmio.write(base + self.TXT_X,      int(x))
        self._mmio.write(base + self.TXT_Y,      int(y))
        self._mmio.write(base + self.TXT_COLOUR, self._rgb(colour))
        self._write_str(id, raw)
        self._mmio.write(base + self.TXT_CTRL, (1 << 6) | (slen & 0x3F))

        self._texts[id] = dict(x=x, y=y, text=text, colour=colour)

    def set_text(self, id, text):
        """Update text string only. Single call for fast in-game updates."""
        self._chk_txt(id)
        if self._texts[id] is None:
            raise RuntimeError(f'Text {id} not configured — call draw_text first')
        raw  = self._expand_icons(str(text))[:self.MAX_TEXT_LEN]
        slen = len(raw)
        self._write_str(id, raw)
        base = self.TXT_BASE + id * self.TXT_STRIDE
        ctrl = self._mmio.read(base + self.TXT_CTRL)
        self._mmio.write(base + self.TXT_CTRL, (ctrl & ~0x3F) | (slen & 0x3F))
        self._texts[id]['text'] = text

    def set_text_colour(self, id, colour):
        self._chk_txt(id)
        self._mmio.write(self.TXT_BASE + id * self.TXT_STRIDE + self.TXT_COLOUR,
                         self._rgb(colour))
        if self._texts[id]:
            self._texts[id]['colour'] = colour

    def move_text(self, id, x, y):
        self._chk_txt(id)
        base = self.TXT_BASE + id * self.TXT_STRIDE
        self._mmio.write(base + self.TXT_X, int(x))
        self._mmio.write(base + self.TXT_Y, int(y))
        if self._texts[id]:
            self._texts[id]['x'] = x
            self._texts[id]['y'] = y

    def enable_text(self, id):
        self._chk_txt(id)
        base = self.TXT_BASE + id * self.TXT_STRIDE
        self._mmio.write(base + self.TXT_CTRL,
                         self._mmio.read(base + self.TXT_CTRL) | (1 << 6))

    def disable_text(self, id):
        self._chk_txt(id)
        base = self.TXT_BASE + id * self.TXT_STRIDE
        self._mmio.write(base + self.TXT_CTRL,
                         self._mmio.read(base + self.TXT_CTRL) & ~(1 << 6))

    def clear_text(self, id):
        self._chk_txt(id)
        base = self.TXT_BASE + id * self.TXT_STRIDE
        for off in range(0, self.TXT_STRIDE, 4):
            self._mmio.write(base + off, 0)
        self._texts[id] = None

    # ──────────────────────────────────────────
    # Bar API
    # ──────────────────────────────────────────

    def draw_bar(self, id, x, y, w, h, fill=(80, 220, 80), amount=100):
        """
        Draw a flat fill bar at (x, y) with dimensions (w, h).
        amount: 0-100 percent (converted to 0-1023 internally).
        The bar fills from left to right. Unfilled area is transparent
        so the sprite underneath shows through.
        """
        self._chk_bar(id)
        base   = self.BAR_BASE + id * self.BAR_STRIDE
        amount = max(0, min(100, int(amount)))
        raw    = (amount * 1023) // 100

        self._mmio.write(base + self.BAR_X,      int(x))
        self._mmio.write(base + self.BAR_Y,      int(y))
        self._mmio.write(base + self.BAR_W,      int(w))
        self._mmio.write(base + self.BAR_H,      int(h))
        self._mmio.write(base + self.BAR_FILL,   self._rgb(fill))
        self._mmio.write(base + self.BAR_AMOUNT, raw)
        self._mmio.write(base + self.BAR_CTRL,   1)

        self._bars[id] = dict(x=x, y=y, w=w, h=h, fill=fill, amount=amount)

    def set_bar_amount(self, id, amount):
        """
        Update fill amount 0-100%. Single MMIO write — fast enough for
        per-frame health/stamina/infection updates.
        """
        self._chk_bar(id)
        if self._bars[id] is None:
            raise RuntimeError(f'Bar {id} not configured — call draw_bar first')
        amount = max(0, min(100, int(amount)))
        raw    = (amount * 1023) // 100
        self._mmio.write(self.BAR_BASE + id * self.BAR_STRIDE + self.BAR_AMOUNT, raw)
        self._bars[id]['amount'] = amount

    def set_bar_colour(self, id, fill):
        """Change fill colour — useful for colour-coded health thresholds."""
        self._chk_bar(id)
        self._mmio.write(self.BAR_BASE + id * self.BAR_STRIDE + self.BAR_FILL,
                         self._rgb(fill))
        if self._bars[id]:
            self._bars[id]['fill'] = fill

    def enable_bar(self, id):
        self._chk_bar(id)
        self._mmio.write(self.BAR_BASE + id * self.BAR_STRIDE + self.BAR_CTRL, 1)

    def disable_bar(self, id):
        self._chk_bar(id)
        self._mmio.write(self.BAR_BASE + id * self.BAR_STRIDE + self.BAR_CTRL, 0)

    def clear_bar(self, id):
        self._chk_bar(id)
        base = self.BAR_BASE + id * self.BAR_STRIDE
        for off in range(0, self.BAR_STRIDE, 4):
            self._mmio.write(base + off, 0)
        self._bars[id] = None

    def clear_all(self):
        for i in range(self.NUM_TEXTS): self.clear_text(i)
        for i in range(self.NUM_BARS):  self.clear_bar(i)

    # ──────────────────────────────────────────
    # Font API
    # ──────────────────────────────────────────

    def load_font(self, path=DEFAULT_FONT):
        expected = self.FONT_CHARS * self.FONT_H
        with open(path, 'rb') as f:
            data = f.read()
        if len(data) != expected:
            raise ValueError(f'Font must be {expected} bytes, got {len(data)}')
        for i, b in enumerate(data):
            self._mmio.write(self.FONT_BASE + i * 4, int(b))
        print(f'Font loaded: {len(data)} bytes, {self.FONT_CHARS} chars')

    def generate_font(self, path=DEFAULT_FONT):
        """Generate built-in 8x16 font and save to disk."""
        font = self._builtin_font()
        with open(path, 'wb') as f:
            f.write(bytes(font))
        print(f'Font saved to {path}')
        return path

    # ──────────────────────────────────────────
    # Debug / info
    # ──────────────────────────────────────────

    def info(self):
        print(f'TextOverlayDriver — {self.NUM_TEXTS} texts, {self.NUM_BARS} bars')
        for i, t in enumerate(self._texts):
            if t:
                print(f'  text {i:2d}: ({t["x"]:4d},{t["y"]:4d}) "{t["text"]}"')
        for i, b in enumerate(self._bars):
            if b:
                print(f'  bar  {i:2d}: ({b["x"]:4d},{b["y"]:4d}) '
                      f'w={b["w"]} h={b["h"]} {b["amount"]}%')

    # ──────────────────────────────────────────
    # Private helpers
    # ──────────────────────────────────────────

    def _chk_txt(self, id):
        if not (0 <= id < self.NUM_TEXTS):
            raise ValueError(f'Text ID {id} out of range 0-{self.NUM_TEXTS-1}')

    def _chk_bar(self, id):
        if not (0 <= id < self.NUM_BARS):
            raise ValueError(f'Bar ID {id} out of range 0-{self.NUM_BARS-1}')

    def _expand_icons(self, text):
        for tag, code in self.ICONS.items():
            text = text.replace(tag, chr(code))
        return text

    def _rgb(self, c):
        # Hardware expects RBG: [23:16]=R [15:8]=B [7:0]=G
        return ((int(c[0]) & 0xFF) << 16) | ((int(c[2]) & 0xFF) << 8) | (int(c[1]) & 0xFF)

    def _write_str(self, id, raw):
        base     = self.TXT_BASE + id * self.TXT_STRIDE + self.TXT_STR
        byte_arr = []
        for ch in raw:
            code = ord(ch)
            byte_arr.append(code if 0x20 <= code <= 0x7F else 0x3F)
        byte_arr = (byte_arr + [0] * self.MAX_TEXT_LEN)[:self.MAX_TEXT_LEN]
        for w in range(8):
            b = byte_arr[w*4:w*4+4]
            self._mmio.write(base + w * 4,
                             b[0] | (b[1] << 8) | (b[2] << 16) | (b[3] << 24))

    def _builtin_font(self):
        font = [0] * (self.FONT_CHARS * self.FONT_H)
        def sc(code, rows):
            b = (code - 0x20) * 16
            for i, r in enumerate(rows):
                if i < 16: font[b+i] = r
        sc(0x20,[0]*16)
        sc(0x21,[0x18,0x18,0x18,0x18,0x18,0x00,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x22,[0x66,0x66,0x24,0,0,0,0,0,0,0,0,0,0,0,0,0])
        sc(0x23,[0x36,0x36,0x7F,0x36,0x7F,0x36,0x36,0,0,0,0,0,0,0,0,0])
        sc(0x24,[0x0C,0x3E,0x60,0x3C,0x06,0x7C,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x25,[0x62,0x66,0x0C,0x18,0x30,0x66,0x46,0,0,0,0,0,0,0,0,0])
        sc(0x26,[0x38,0x6C,0x38,0x76,0xDC,0xCC,0x76,0,0,0,0,0,0,0,0,0])
        sc(0x27,[0x18,0x18,0x30,0,0,0,0,0,0,0,0,0,0,0,0,0])
        sc(0x28,[0x0C,0x18,0x30,0x30,0x30,0x18,0x0C,0,0,0,0,0,0,0,0,0])
        sc(0x29,[0x30,0x18,0x0C,0x0C,0x0C,0x18,0x30,0,0,0,0,0,0,0,0,0])
        sc(0x2A,[0x00,0x66,0x3C,0xFF,0x3C,0x66,0x00,0,0,0,0,0,0,0,0,0])
        sc(0x2B,[0x00,0x18,0x18,0x7E,0x18,0x18,0x00,0,0,0,0,0,0,0,0,0])
        sc(0x2C,[0x00,0x00,0x00,0x00,0x18,0x18,0x30,0,0,0,0,0,0,0,0,0])
        sc(0x2D,[0x00,0x00,0x00,0x7E,0x00,0x00,0x00,0,0,0,0,0,0,0,0,0])
        sc(0x2E,[0x00,0x00,0x00,0x00,0x00,0x18,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x2F,[0x06,0x0C,0x0C,0x18,0x30,0x60,0x60,0,0,0,0,0,0,0,0,0])
        sc(0x30,[0x3C,0x66,0x6E,0x76,0x66,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x31,[0x18,0x38,0x18,0x18,0x18,0x18,0x7E,0,0,0,0,0,0,0,0,0])
        sc(0x32,[0x3C,0x66,0x06,0x0C,0x18,0x30,0x7E,0,0,0,0,0,0,0,0,0])
        sc(0x33,[0x3C,0x66,0x06,0x1C,0x06,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x34,[0x0C,0x1C,0x2C,0x4C,0x7E,0x0C,0x0C,0,0,0,0,0,0,0,0,0])
        sc(0x35,[0x7E,0x60,0x7C,0x06,0x06,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x36,[0x1C,0x30,0x60,0x7C,0x66,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x37,[0x7E,0x06,0x0C,0x18,0x30,0x30,0x30,0,0,0,0,0,0,0,0,0])
        sc(0x38,[0x3C,0x66,0x66,0x3C,0x66,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x39,[0x3C,0x66,0x66,0x3E,0x06,0x0C,0x38,0,0,0,0,0,0,0,0,0])
        sc(0x3A,[0x00,0x18,0x18,0x00,0x18,0x18,0x00,0,0,0,0,0,0,0,0,0])
        sc(0x3B,[0x00,0x18,0x18,0x00,0x18,0x18,0x30,0,0,0,0,0,0,0,0,0])
        sc(0x3C,[0x0C,0x18,0x30,0x60,0x30,0x18,0x0C,0,0,0,0,0,0,0,0,0])
        sc(0x3D,[0x00,0x00,0x7E,0x00,0x7E,0x00,0x00,0,0,0,0,0,0,0,0,0])
        sc(0x3E,[0x60,0x30,0x18,0x0C,0x18,0x30,0x60,0,0,0,0,0,0,0,0,0])
        sc(0x3F,[0x3C,0x66,0x06,0x0C,0x18,0x00,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x40,[0x3C,0x66,0x6E,0x6A,0x6E,0x60,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x41,[0x18,0x3C,0x66,0x7E,0x66,0x66,0x66,0,0,0,0,0,0,0,0,0])
        sc(0x42,[0x7C,0x66,0x66,0x7C,0x66,0x66,0x7C,0,0,0,0,0,0,0,0,0])
        sc(0x43,[0x3C,0x66,0x60,0x60,0x60,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x44,[0x78,0x6C,0x66,0x66,0x66,0x6C,0x78,0,0,0,0,0,0,0,0,0])
        sc(0x45,[0x7E,0x60,0x60,0x7C,0x60,0x60,0x7E,0,0,0,0,0,0,0,0,0])
        sc(0x46,[0x7E,0x60,0x60,0x7C,0x60,0x60,0x60,0,0,0,0,0,0,0,0,0])
        sc(0x47,[0x3C,0x66,0x60,0x6E,0x66,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x48,[0x66,0x66,0x66,0x7E,0x66,0x66,0x66,0,0,0,0,0,0,0,0,0])
        sc(0x49,[0x3C,0x18,0x18,0x18,0x18,0x18,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x4A,[0x1E,0x0C,0x0C,0x0C,0x0C,0x6C,0x38,0,0,0,0,0,0,0,0,0])
        sc(0x4B,[0x66,0x6C,0x78,0x70,0x78,0x6C,0x66,0,0,0,0,0,0,0,0,0])
        sc(0x4C,[0x60,0x60,0x60,0x60,0x60,0x60,0x7E,0,0,0,0,0,0,0,0,0])
        sc(0x4D,[0x63,0x77,0x7F,0x6B,0x63,0x63,0x63,0,0,0,0,0,0,0,0,0])
        sc(0x4E,[0x66,0x76,0x7E,0x7E,0x6E,0x66,0x66,0,0,0,0,0,0,0,0,0])
        sc(0x4F,[0x3C,0x66,0x66,0x66,0x66,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x50,[0x7C,0x66,0x66,0x7C,0x60,0x60,0x60,0,0,0,0,0,0,0,0,0])
        sc(0x51,[0x3C,0x66,0x66,0x66,0x6E,0x3C,0x06,0,0,0,0,0,0,0,0,0])
        sc(0x52,[0x7C,0x66,0x66,0x7C,0x6C,0x66,0x66,0,0,0,0,0,0,0,0,0])
        sc(0x53,[0x3C,0x66,0x60,0x3C,0x06,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x54,[0x7E,0x18,0x18,0x18,0x18,0x18,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x55,[0x66,0x66,0x66,0x66,0x66,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x56,[0x66,0x66,0x66,0x66,0x66,0x3C,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x57,[0x63,0x63,0x63,0x6B,0x7F,0x77,0x63,0,0,0,0,0,0,0,0,0])
        sc(0x58,[0x66,0x66,0x3C,0x18,0x3C,0x66,0x66,0,0,0,0,0,0,0,0,0])
        sc(0x59,[0x66,0x66,0x66,0x3C,0x18,0x18,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x5A,[0x7E,0x06,0x0C,0x18,0x30,0x60,0x7E,0,0,0,0,0,0,0,0,0])
        sc(0x5B,[0x3C,0x30,0x30,0x30,0x30,0x30,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x5C,[0x60,0x30,0x30,0x18,0x0C,0x06,0x06,0,0,0,0,0,0,0,0,0])
        sc(0x5D,[0x3C,0x0C,0x0C,0x0C,0x0C,0x0C,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x5E,[0x08,0x1C,0x36,0x63,0,0,0,0,0,0,0,0,0,0,0,0])
        sc(0x5F,[0,0,0,0,0,0,0,0xFF,0,0,0,0,0,0,0,0])
        sc(0x60,[0x00,0x00,0x6C,0xFE,0xFE,0x7C,0x38,0x10,0,0,0,0,0,0,0,0])
        sc(0x61,[0x00,0x3C,0x7E,0xDB,0xFF,0xFF,0x66,0x7E,0x3C,0,0,0,0,0,0,0])
        sc(0x62,[0x00,0x00,0xC6,0x6C,0x38,0x38,0x6C,0xC6,0,0,0,0,0,0,0,0])
        sc(0x63,[0x00,0x00,0x02,0x06,0x0C,0x98,0xF0,0x60,0,0,0,0,0,0,0,0])
        sc(0x64,[0x00,0x18,0x3C,0x7E,0xFF,0xFF,0x18,0x18,0x18,0,0,0,0,0,0,0])
        sc(0x65,[0x00,0x18,0x18,0x18,0xFF,0xFF,0x7E,0x3C,0x18,0,0,0,0,0,0,0])
        sc(0x66,[0x00,0x10,0x30,0x60,0xFF,0xFF,0x60,0x30,0x10,0,0,0,0,0,0,0])
        sc(0x67,[0x00,0x08,0x0C,0x06,0xFF,0xFF,0x06,0x0C,0x08,0,0,0,0,0,0,0])
        sc(0x68,[0x10,0x38,0x38,0x7C,0x6C,0xFE,0xC6,0xFF,0,0,0,0,0,0,0,0])
        sc(0x69,[0x1C,0x38,0x70,0xFF,0x1E,0x3C,0x78,0,0,0,0,0,0,0,0,0])
        sc(0x6A,[0x3C,0x7E,0x66,0x7E,0x3C,0x7C,0x1E,0x0C,0,0,0,0,0,0,0,0])
        sc(0x6B,[0x18,0x18,0xFF,0xFF,0x18,0x18,0x00,0x66,0x66,0,0,0,0,0,0,0])
        sc(0x6C,[0x38,0x18,0x18,0x18,0x18,0x18,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x6D,[0x00,0x00,0x6C,0x7E,0x7E,0x66,0x66,0,0,0,0,0,0,0,0,0])
        sc(0x6E,[0x00,0x00,0x7C,0x66,0x66,0x66,0x66,0,0,0,0,0,0,0,0,0])
        sc(0x6F,[0x00,0x00,0x3C,0x66,0x66,0x66,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x70,[0x00,0x00,0x7C,0x66,0x66,0x7C,0x60,0x60,0,0,0,0,0,0,0,0])
        sc(0x71,[0x00,0x00,0x3E,0x66,0x66,0x3E,0x06,0x06,0,0,0,0,0,0,0,0])
        sc(0x72,[0x00,0x00,0x6C,0x76,0x60,0x60,0x60,0,0,0,0,0,0,0,0,0])
        sc(0x73,[0x00,0x00,0x3C,0x60,0x3C,0x06,0x7C,0,0,0,0,0,0,0,0,0])
        sc(0x74,[0x30,0x30,0x7C,0x30,0x30,0x34,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x75,[0x00,0x00,0x66,0x66,0x66,0x66,0x3E,0,0,0,0,0,0,0,0,0])
        sc(0x76,[0x00,0x00,0x66,0x66,0x66,0x3C,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x77,[0x00,0x00,0x63,0x6B,0x7F,0x77,0x63,0,0,0,0,0,0,0,0,0])
        sc(0x78,[0x00,0x00,0x66,0x3C,0x18,0x3C,0x66,0,0,0,0,0,0,0,0,0])
        sc(0x79,[0x00,0x00,0x66,0x66,0x3E,0x06,0x3C,0,0,0,0,0,0,0,0,0])
        sc(0x7A,[0x00,0x00,0x7E,0x0C,0x18,0x30,0x7E,0,0,0,0,0,0,0,0,0])
        sc(0x7B,[0x0E,0x18,0x18,0x70,0x18,0x18,0x0E,0,0,0,0,0,0,0,0,0])
        sc(0x7C,[0x18,0x18,0x18,0x18,0x18,0x18,0x18,0,0,0,0,0,0,0,0,0])
        sc(0x7D,[0x70,0x18,0x18,0x0E,0x18,0x18,0x70,0,0,0,0,0,0,0,0,0])
        sc(0x7E,[0x76,0xDC,0,0,0,0,0,0,0,0,0,0,0,0,0,0])
        return font
