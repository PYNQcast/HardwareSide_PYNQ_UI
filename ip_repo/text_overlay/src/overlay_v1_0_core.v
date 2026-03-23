`timescale 1 ns / 1 ps

// overlay_v1_0_core.v - Pixel pipeline
// Renders: 16 text strings + 4 flat fill bars
// Boxes removed - sprites handle all decorative framing
//
// Bar rendering:
//   A bar is a flat rectangle at (x, y, w, h).
//   Pixels with hcount < x + fill_pixels are drawn in fill_colour.
//   fill_pixels = (amount * w) / 1023  -- computed as (amount * w) >> 10
//   No border, no background - the sprite underneath provides framing.
//
// 3-stage pipeline (unchanged from previous):
//   Stage 0: bounds check, bar fill calc, font address
//   Stage 1: latch font_data
//   Stage 2: output mux

module overlay_v1_0_core #(
    parameter integer C_AXIS_TDATA_WIDTH = 24,
    parameter integer NUM_TEXTS          = 16,
    parameter integer NUM_BARS           = 4,
    parameter integer TEXT_BITS          = 320,
    parameter integer BAR_BITS           = 80
)(
    input  wire                               aclk,
    input  wire                               aresetn,

    input  wire                               s_tvalid,
    input  wire [C_AXIS_TDATA_WIDTH-1:0]      s_tdata,
    input  wire [(C_AXIS_TDATA_WIDTH/8)-1:0]  s_tstrb,
    input  wire                               s_tlast,
    input  wire                               s_tuser,
    output wire                               s_tready,

    output reg                                m_tvalid,
    output reg  [C_AXIS_TDATA_WIDTH-1:0]      m_tdata,
    output reg  [(C_AXIS_TDATA_WIDTH/8)-1:0]  m_tstrb,
    output reg                                m_tlast,
    output reg                                m_tuser,
    input  wire                               m_tready,

    input  wire [NUM_TEXTS*TEXT_BITS-1:0]     text_data,
    input  wire [NUM_BARS*BAR_BITS-1:0]       bar_data,

    output reg  [11:0]                        font_addr,
    input  wire [7:0]                         font_data
);

    assign s_tready = m_tready;
    wire fire = s_tvalid & s_tready;

    // ?? Unpack text fields ??
    // TEXT_BITS=320:
    //   [0]       enabled
    //   [6:1]     len
    //   [17:7]    x
    //   [28:18]   y
    //   [52:29]   colour [23:0]
    //   [54:53]   unused
    //   [310:55]  string [255:0]
    //   [319:311] unused
    wire        txt_en     [0:NUM_TEXTS-1];
    wire [5:0]  txt_len    [0:NUM_TEXTS-1];
    wire [10:0] txt_x      [0:NUM_TEXTS-1];
    wire [10:0] txt_y      [0:NUM_TEXTS-1];
    wire [23:0] txt_colour [0:NUM_TEXTS-1];
    wire [255:0] txt_str   [0:NUM_TEXTS-1];

    genvar ti;
    generate
        for (ti = 0; ti < NUM_TEXTS; ti = ti + 1) begin : unpack_txt
            assign txt_en[ti]     = text_data[ti*TEXT_BITS +  0];
            assign txt_len[ti]    = text_data[ti*TEXT_BITS +  1 +: 6];
            assign txt_x[ti]      = text_data[ti*TEXT_BITS +  7 +: 11];
            assign txt_y[ti]      = text_data[ti*TEXT_BITS + 18 +: 11];
            assign txt_colour[ti] = text_data[ti*TEXT_BITS + 29 +: 24];
            assign txt_str[ti]    = text_data[ti*TEXT_BITS + 55 +: 256];
        end
    endgenerate

    // ?? Unpack bar fields ??
    // BAR_BITS=80:
    //   [0]       enabled
    //   [11:1]    x
    //   [22:12]   y
    //   [33:23]   w
    //   [44:34]   h
    //   [68:45]   fill colour [23:0]
    //   [78:69]   amount [9:0]
    //   [79]      unused
    wire        bar_en     [0:NUM_BARS-1];
    wire [10:0] bar_x      [0:NUM_BARS-1];
    wire [10:0] bar_y      [0:NUM_BARS-1];
    wire [10:0] bar_w      [0:NUM_BARS-1];
    wire [10:0] bar_h      [0:NUM_BARS-1];
    wire [23:0] bar_fill   [0:NUM_BARS-1];
    wire [9:0]  bar_amount [0:NUM_BARS-1];

    genvar bi;
    generate
        for (bi = 0; bi < NUM_BARS; bi = bi + 1) begin : unpack_bar
            assign bar_en[bi]     = bar_data[bi*BAR_BITS +  0];
            assign bar_x[bi]      = bar_data[bi*BAR_BITS +  1 +: 11];
            assign bar_y[bi]      = bar_data[bi*BAR_BITS + 12 +: 11];
            assign bar_w[bi]      = bar_data[bi*BAR_BITS + 23 +: 11];
            assign bar_h[bi]      = bar_data[bi*BAR_BITS + 34 +: 11];
            assign bar_fill[bi]   = bar_data[bi*BAR_BITS + 45 +: 24];
            assign bar_amount[bi] = bar_data[bi*BAR_BITS + 69 +: 10];
        end
    endgenerate

    // ?? Pixel counter ??
    reg [10:0] hcount;
    reg [10:0] vcount;

    always @(posedge aclk) begin
        if (!aresetn) begin
            hcount <= 0; vcount <= 0;
        end else if (fire) begin
            if (s_tuser) begin
                hcount <= 0; vcount <= 0;
            end else if (s_tlast) begin
                hcount <= 0; vcount <= vcount + 1;
            end else
                hcount <= hcount + 1;
        end
    end

    // ?? Stage 0 ??
    reg        s0_valid;
    reg [23:0] s0_tdata;
    reg [2:0]  s0_tstrb;
    reg        s0_tlast;
    reg        s0_tuser;

    reg        s0_bar_hit [0:NUM_BARS-1];
    reg [23:0] s0_bar_col [0:NUM_BARS-1];

    reg        s0_txt_hit    [0:NUM_TEXTS-1];
    reg [2:0]  s0_txt_bitcol [0:NUM_TEXTS-1];
    reg [23:0] s0_txt_col    [0:NUM_TEXTS-1];

    // Temp vars
    reg [10:0] t0_tx, t0_ty;
    reg [5:0]  t0_char_idx;
    reg [3:0]  t0_char_row;
    reg [2:0]  t0_bit_col;
    reg [7:0]  t0_char_ascii;
    reg [10:0] t0_txt_w;
    // Bar fill pixel calculation: fill_px = (amount * w) >> 10
    // amount is 10-bit (0-1023), w is 11-bit - product is 21 bits
    reg [20:0] t0_fill_px_full;
    reg [10:0] t0_fill_px;
    reg [10:0] t0_dx;

    integer b0, t0;

    always @(posedge aclk) begin
        if (!aresetn) begin
            s0_valid <= 0;
        end else if (fire) begin
            s0_valid <= s_tvalid;
            s0_tdata <= s_tdata;
            s0_tstrb <= s_tstrb;
            s0_tlast <= s_tlast;
            s0_tuser <= s_tuser;

            // ?? Bar checks ??
            for (b0 = 0; b0 < NUM_BARS; b0 = b0 + 1) begin
                if (bar_en[b0] &&
                    hcount >= bar_x[b0] && hcount < bar_x[b0] + bar_w[b0] &&
                    vcount >= bar_y[b0] && vcount < bar_y[b0] + bar_h[b0]) begin

                    // fill_px = (amount * w) >> 10
                    // For 100% (amount=1023): fill_px ? w (off by w/1023, negligible)
                    t0_fill_px_full = bar_amount[b0] * bar_w[b0];
                    t0_fill_px      = t0_fill_px_full[20:10];
                    t0_dx           = hcount - bar_x[b0];

                    if (t0_dx < t0_fill_px) begin
                        s0_bar_hit[b0] <= 1'b1;
                        s0_bar_col[b0] <= bar_fill[b0];
                    end else begin
                        // In bar bounds but beyond fill amount - transparent
                        s0_bar_hit[b0] <= 1'b0;
                        s0_bar_col[b0] <= 24'd0;
                    end

                end else begin
                    s0_bar_hit[b0] <= 1'b0;
                    s0_bar_col[b0] <= 24'd0;
                end
            end

            // ?? Text checks ??
            font_addr <= 12'd0;
            for (t0 = 0; t0 < NUM_TEXTS; t0 = t0 + 1) begin
                t0_txt_w = {5'd0, txt_len[t0]} << 3;
                if (txt_en[t0] &&
                    hcount >= txt_x[t0] && hcount < txt_x[t0] + t0_txt_w &&
                    vcount >= txt_y[t0] && vcount < txt_y[t0] + 11'd16) begin

                    t0_tx         = hcount - txt_x[t0];
                    t0_ty         = vcount - txt_y[t0];
                    t0_char_idx   = t0_tx[10:3];
                    t0_char_row   = t0_ty[3:0];
                    t0_bit_col    = t0_tx[2:0];
                    t0_char_ascii = txt_str[t0][t0_char_idx*8 +: 8];

                    if (t0_char_ascii >= 8'h20 && t0_char_ascii <= 8'h7F) begin
                        s0_txt_hit[t0]    <= 1'b1;
                        s0_txt_bitcol[t0] <= t0_bit_col;
                        s0_txt_col[t0]    <= txt_colour[t0];
                        font_addr <= (t0_char_ascii - 8'h20) * 12'd16 + {8'd0, t0_char_row};
                    end else begin
                        s0_txt_hit[t0] <= 1'b0;
                    end
                end else begin
                    s0_txt_hit[t0] <= 1'b0;
                end
            end
        end
    end

    // ?? Stage 1: latch font data ??
    reg        s1_valid;
    reg [23:0] s1_tdata;
    reg [2:0]  s1_tstrb;
    reg        s1_tlast;
    reg        s1_tuser;
    reg        s1_bar_hit [0:NUM_BARS-1];
    reg [23:0] s1_bar_col [0:NUM_BARS-1];
    reg        s1_txt_hit    [0:NUM_TEXTS-1];
    reg [2:0]  s1_txt_bitcol [0:NUM_TEXTS-1];
    reg [23:0] s1_txt_col    [0:NUM_TEXTS-1];
    reg [7:0]  s1_font_data;

    integer b1, t1;

    always @(posedge aclk) begin
        if (!aresetn) begin
            s1_valid <= 0; s1_font_data <= 8'd0;
        end else begin
            s1_valid     <= s0_valid;
            s1_tdata     <= s0_tdata;
            s1_tstrb     <= s0_tstrb;
            s1_tlast     <= s0_tlast;
            s1_tuser     <= s0_tuser;
            s1_font_data <= font_data;
            for (t1 = 0; t1 < NUM_TEXTS; t1 = t1 + 1) begin
                s1_txt_hit[t1]    <= s0_txt_hit[t1];
                s1_txt_bitcol[t1] <= s0_txt_bitcol[t1];
                s1_txt_col[t1]    <= s0_txt_col[t1];
            end
            for (b1 = 0; b1 < NUM_BARS; b1 = b1 + 1) begin
                s1_bar_hit[b1] <= s0_bar_hit[b1];
                s1_bar_col[b1] <= s0_bar_col[b1];
            end
        end
    end

    // ?? Stage 2: output mux ??
    // Priority: text on top, bars underneath, sprite pixel beneath that
    reg [23:0] s1_out;
    integer b2, t2;

    always @(posedge aclk) begin
        if (!aresetn) begin
            m_tvalid <= 0;
        end else begin
            m_tvalid <= s1_valid;
            m_tstrb  <= s1_tstrb;
            m_tlast  <= s1_tlast;
            m_tuser  <= s1_tuser;

            s1_out = s1_tdata;

            // Bars (lower priority than text)
            for (b2 = 0; b2 < NUM_BARS; b2 = b2 + 1) begin
                if (s1_bar_hit[b2])
                    s1_out = s1_bar_col[b2];
            end

            // Text (highest priority)
            for (t2 = 0; t2 < NUM_TEXTS; t2 = t2 + 1) begin
                if (s1_txt_hit[t2] && s1_font_data[7 - s1_txt_bitcol[t2]])
                    s1_out = s1_txt_col[t2];
            end

            m_tdata <= s1_out;
        end
    end

endmodule