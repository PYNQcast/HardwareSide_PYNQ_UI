# HardwareSide\_PYNQ\_UI Extension

Hardware UI overlay for the PYNQ-Z1, part of the **PYNQcast** game engine platform. Provides two compositing IPs chained inline on the AXI-Stream pixel pipeline: a textbox IP, a text overlay with glyph BRAM, and fill bars. All elements are configured entirely through AXI-Lite register writes from the PS — no bitstream changes required between applications.

![Vivado 2020.2](https://img.shields.io/badge/Vivado-2020.2-blue)
![Board](https://img.shields.io/badge/Board-PYNQ--Z1-green)
![FPGA](https://img.shields.io/badge/FPGA-XC7Z020-orange)
---

## Repository structure

```
HardwareSide_PYNQ_UI/
├── bitstream/
│   ├── sprite_bd_wrapper.bit     # compiled bitstream
│   └── sprite_bd_wrapper.hwh     # hardware handoff (required by PYNQ)
├── ip_repo/
│   ├── axis_checkerboard_1.0/    # test pattern generator
│   ├── hdmi_720p_60hz/           # VDMA-free HDMI output IP
│   ├── sprite_overlay_v1/        # sprite compositing IP
│   └── text_overlay/             # text + fill bar overlay IP
├── notebooks/
│   ├── font_8x16.bin             # bitmap font loaded into BRAM at startup
│   ├── pathogen_ui.ipynb         # demo notebook
│   ├── textbox_driver.py         # PS-side textbox driver
│   └── text_overlay_driver.py    # PS-side text overlay driver
├── src/
│   └── constraints/
│       └── constraints_v1.xdc    # pin constraints for PYNQ-Z1
├── vivado-library/               # Digilent IP library (git submodule)
└── vivado/
    └── Overlay.tcl               # Vivado project rebuild script
```

---

## Option A — Use the prebuilt bitstream

If you just want to run the overlay without rebuilding in Vivado, skip straight to step 2.

### 1. Copy files to the PYNQ board

Connect to the board over the network (default address `192.168.2.99`) or via Samba (`\\192.168.2.99\xilinx`). Copy the following files into the same directory on the board — for example `/home/xilinx/jupyter_notebooks/`:

```
bitstream/sprite_bd_wrapper.bit
bitstream/sprite_bd_wrapper.hwh
notebooks/font_8x16.bin
notebooks/pathogen_ui.ipynb
notebooks/textbox_driver.py
notebooks/text_overlay_driver.py
```

The `.bit` and `.hwh` files **must share the same base name** and be in the same directory as the notebook that loads them.

### 2. Open the notebook

Navigate to the directory in Jupyter (`http://192.168.2.99:9090`) and open `pathogen_ui.ipynb`. Run the cells in order. The first cell loads the overlay:

```python
from pynq import Overlay
ol = Overlay("sprite_bd_wrapper.bit")
```

The font binary is written into the text overlay BRAM by the driver at startup — make sure `font_8x16.bin` is in the same directory.

### 3. Using the drivers

```python
from textbox_driver import TextboxDriver
from text_overlay_driver import TextOverlayDriver

tb  = TextboxDriver(ol)
txt = TextOverlayDriver(ol, "font_8x16.bin")

# Draw a textbox at (x=10, y=10), width=200, height=40
tb.set_box(slot=0, x=10, y=10, w=200, h=40,
           bg_colour=0x001E3A, outline_colour=0xF7A541, thickness=2)

# Write text into slot 0 at position (x=14, y=16), white
txt.write(slot=0, x=14, y=16, text="HEALTH", colour=0xFFFFFF)
```

Fill bar example:

```python
# Set fill bar slot 1 to 72% full, green
tb.set_fill_bar(slot=1, x=10, y=60, w=200, h=20,
                fill_pct=72, fill_colour=0x7BD88F)
```

---

## Option B — Rebuild from source in Vivado

### Requirements

- Vivado 2020.1 or later (tested on 2020.1)
- PYNQ-Z1 board files installed ([download here](https://www.xilinx.com/support/documentation/boards_and_kits/install.htm))

### 1. Clone the repository with submodules

The project depends on the [Digilent vivado-library](https://github.com/Digilent/vivado-library) for the `rgb2dvi` and related IPs. Clone with `--recurse-submodules` to pull it in automatically:

```bash
git clone --recurse-submodules https://github.com/PYNQcast/HardwareSide_PYNQ_UI.git
cd HardwareSide_PYNQ_UI
```

If you already cloned without the flag, run:

```bash
git submodule update --init --recursive
```

### 2. Add IP repository paths in Vivado

Before opening or sourcing the project, Vivado needs to know where to find the custom IPs. Add both paths under:

```
Tools → Settings → IP → Repository
```

Add the following two directories:

| Path | Contents |
|------|----------|
| `HardwareSide_PYNQ_UI/ip_repo` | Custom overlay IPs (textbox, text overlay, sprite, HDMI) |
| `HardwareSide_PYNQ_UI/vivado-library` | Digilent IPs (rgb2dvi, etc.) |

Click **Add**, select each folder, then click **OK**. Vivado will scan and register all IPs found in both locations.

### 3. Rebuild the Vivado project

Open Vivado, then in the Tcl console run:

```tcl
cd {C:/path/to/HardwareSide_PYNQ_UI/vivado}
source Overlay.tcl
```

Once the project opens, generate the bitstream:

```
Flow Navigator → Generate Bitstream
```

### 4. Export the hardware handoff

After bitstream generation completes:

```
File → Export → Export Hardware → Include bitstream → OK
```

Rename the outputs to match the existing names if needed:

```
sprite_bd_wrapper.bit
sprite_bd_wrapper.hwh
```

### 5. Deploy to the board

Follow Option A from step 1 onwards, substituting your newly generated bitstream and handoff files.

---

## Notes

- The `axis_checkerboard_1.0` IP generates a test pattern used as the background pixel source during standalone testing. In the full PYNQcast pipeline it is replaced by the raycaster AXI-Stream output.
- The text overlay and sprite IP share the same glyph BRAM. Custom sprites are uploaded by writing bitmap data directly into the BRAM via MMIO from the PS — see `text_overlay_driver.py` for the upload function.
- The `vivado-library` submodule is pinned to commit `f4613ff`. Do not update it without verifying compatibility with the block design.
