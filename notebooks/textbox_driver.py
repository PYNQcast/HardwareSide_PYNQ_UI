"""
sprite_driver.py — Textbox compositor driver

8 textboxes, each with position, size, background colour,
outline colour and outline thickness.

Register map:
  0x0000 + box*0x20   (8 boxes x 32 bytes)
    +0x00 ctrl        bit0 = enable
    +0x04 x           [10:0]
    +0x08 y           [10:0]
    +0x0C dims        {h[21:11], w[10:0]}
    +0x10 bg_colour   [23:0] {R,G,B}
    +0x14 ol_colour   [23:0] {R,G,B}
    +0x18 ol_thick    [4:0]  0=no outline, max=31px
"""

from pynq import MMIO

BOX_BASE   = 0x0000
BOX_STRIDE = 0x0020

BOX_CTRL   = 0x00
BOX_X      = 0x04
BOX_Y      = 0x08
BOX_DIMS   = 0x0C
BOX_BG     = 0x10
BOX_OL     = 0x14
BOX_THICK  = 0x18


def _pack_colour(r, g, b):
    return ((r & 0xFF) << 16) | ((g & 0xFF) << 8) | (b & 0xFF)


class SpriteDriver:
    """Textbox compositor driver. Despite the class name, manages textboxes."""

    NUM_BOXES     = 8
    DEFAULT_BASE  = 0x43C80000
    DEFAULT_RANGE = 0x1000

    def __init__(self, base_address=DEFAULT_BASE, address_range=DEFAULT_RANGE):
        self._mmio  = MMIO(base_address, address_range)
        self._boxes = [None] * self.NUM_BOXES
        self.clear_all()
        print(f'TextboxDriver @ 0x{base_address:08X}  {self.NUM_BOXES} boxes')

    # ── Core API ──────────────────────────────────────────────────────────────

    def draw_box(self, box, x, y, w, h,
                 bg=(26, 26, 46),
                 outline=(255, 255, 255),
                 thickness=2):
        """
        Draw a filled rectangle with optional outline.

        box       : slot 0-7
        x, y      : top-left position on screen
        w, h      : width and height in pixels
        bg        : background colour (R, G, B)
        outline   : outline colour (R, G, B)
        thickness : outline thickness in pixels (0 = no outline)
        """
        self._chk(box)
        base = BOX_BASE + box * BOX_STRIDE
        self._mmio.write(base + BOX_X,     int(x))
        self._mmio.write(base + BOX_Y,     int(y))
        self._mmio.write(base + BOX_DIMS,  (int(h) << 11) | int(w))
        self._mmio.write(base + BOX_BG,    _pack_colour(*bg))
        self._mmio.write(base + BOX_OL,    _pack_colour(*outline))
        self._mmio.write(base + BOX_THICK, int(thickness))
        self._mmio.write(base + BOX_CTRL,  1)  # enable

        self._boxes[box] = dict(
            x=int(x), y=int(y), w=int(w), h=int(h),
            bg=bg, outline=outline, thickness=int(thickness)
        )
        print(f'Box {box}: ({x},{y}) {w}x{h}  '
              f'bg=#{_pack_colour(*bg):06X}  '
              f'ol=#{_pack_colour(*outline):06X}  '
              f'thick={thickness}')

    def set_bg(self, box, r, g, b):
        """Change background colour without redrawing."""
        self._chk(box)
        self._mmio.write(BOX_BASE + box*BOX_STRIDE + BOX_BG, _pack_colour(r,g,b))
        if self._boxes[box]: self._boxes[box]['bg'] = (r,g,b)

    def set_outline(self, box, r, g, b):
        """Change outline colour without redrawing."""
        self._chk(box)
        self._mmio.write(BOX_BASE + box*BOX_STRIDE + BOX_OL, _pack_colour(r,g,b))
        if self._boxes[box]: self._boxes[box]['outline'] = (r,g,b)

    def set_thickness(self, box, thickness):
        """Change outline thickness. 0 = no outline."""
        self._chk(box)
        self._mmio.write(BOX_BASE + box*BOX_STRIDE + BOX_THICK, int(thickness))
        if self._boxes[box]: self._boxes[box]['thickness'] = int(thickness)

    def move(self, box, x, y):
        """Move a box to a new position."""
        self._chk(box)
        base = BOX_BASE + box * BOX_STRIDE
        self._mmio.write(base + BOX_X, int(x))
        self._mmio.write(base + BOX_Y, int(y))
        if self._boxes[box]:
            self._boxes[box]['x'] = int(x)
            self._boxes[box]['y'] = int(y)

    def resize(self, box, w, h):
        """Resize a box."""
        self._chk(box)
        self._mmio.write(BOX_BASE + box*BOX_STRIDE + BOX_DIMS,
                         (int(h) << 11) | int(w))
        if self._boxes[box]:
            self._boxes[box]['w'] = int(w)
            self._boxes[box]['h'] = int(h)

    def enable(self, box):
        self._chk(box)
        self._mmio.write(BOX_BASE + box*BOX_STRIDE + BOX_CTRL, 1)

    def disable(self, box):
        self._chk(box)
        self._mmio.write(BOX_BASE + box*BOX_STRIDE + BOX_CTRL, 0)

    def clear_slot(self, box):
        self._chk(box)
        base = BOX_BASE + box * BOX_STRIDE
        for off in [BOX_CTRL, BOX_X, BOX_Y, BOX_DIMS,
                    BOX_BG, BOX_OL, BOX_THICK]:
            self._mmio.write(base + off, 0)
        self._boxes[box] = None

    def clear_all(self):
        for i in range(self.NUM_BOXES):
            self.clear_slot(i)

    def verify(self, box):
        """Read back registers to confirm writes landed."""
        self._chk(box)
        base = BOX_BASE + box * BOX_STRIDE
        ctrl  = self._mmio.read(base + BOX_CTRL)
        x     = self._mmio.read(base + BOX_X)     & 0x7FF
        y     = self._mmio.read(base + BOX_Y)     & 0x7FF
        dims  = self._mmio.read(base + BOX_DIMS)
        w     = dims & 0x7FF
        h     = (dims >> 11) & 0x7FF
        bg    = self._mmio.read(base + BOX_BG)    & 0xFFFFFF
        ol    = self._mmio.read(base + BOX_OL)    & 0xFFFFFF
        thick = self._mmio.read(base + BOX_THICK) & 0x1F
        print(f'Box {box}: enabled={bool(ctrl&1)}  ({x},{y}) {w}x{h}  '
              f'bg=#{bg:06X}  ol=#{ol:06X}  thick={thick}')

    def info(self):
        print(f'TextboxDriver — {self.NUM_BOXES} boxes')
        for i, b in enumerate(self._boxes):
            if b:
                print(f'  box {i}: ({b["x"]},{b["y"]}) {b["w"]}x{b["h"]}  '
                      f'bg={b["bg"]}  ol={b["outline"]}  thick={b["thickness"]}')

    def _chk(self, box):
        if not (0 <= box < self.NUM_BOXES):
            raise ValueError(f'Box {box} out of range 0-{self.NUM_BOXES-1}')