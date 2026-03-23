`timescale 1ns/1ps
// sprite_v1_0_core.v - Textbox pixel compositor
//
// For each pixel, checks all 8 boxes in parallel.
// If pixel falls inside a box:
//   - Within outline border -> outline colour
//   - Otherwise -> background colour
// Highest box number wins (priority).
//
// Pipeline: 1 stage (pure combinatorial check, registered output)
// Background delay: 1 cycle

module sprite_v1_0_core #(
    parameter NUM_BOXES = 8
)(
    input  wire        pclk,
    input  wire        resetn,
    input  wire [10:0] hcount,
    input  wire [10:0] vcount,

    input  wire [23:0] s_axis_tdata,
    input  wire        s_axis_tvalid,
    input  wire        s_axis_tlast,
    input  wire        s_axis_tuser,
    input  wire [2:0]  s_axis_tstrb,
    output wire        s_axis_tready,
    output reg  [23:0] m_axis_tdata,
    output reg         m_axis_tvalid,
    output reg         m_axis_tlast,
    output reg         m_axis_tuser,
    output reg  [2:0]  m_axis_tstrb,
    input  wire        m_axis_tready,

    input  wire [NUM_BOXES-1:0]    box_enable,
    input  wire [NUM_BOXES*11-1:0] box_x,
    input  wire [NUM_BOXES*11-1:0] box_y,
    input  wire [NUM_BOXES*11-1:0] box_w,
    input  wire [NUM_BOXES*11-1:0] box_h,
    input  wire [NUM_BOXES*24-1:0] box_bg,
    input  wire [NUM_BOXES*24-1:0] box_ol,
    input  wire [NUM_BOXES*5-1:0]  box_thick
);

    assign s_axis_tready = m_axis_tready;

    // Background delay: 1 cycle
    reg [23:0] pd1;
    reg        vd1, ld1, ud1;
    reg [2:0]  sd1;

    always @(posedge pclk) begin
        pd1 <= s_axis_tdata;
        vd1 <= s_axis_tvalid;
        ld1 <= s_axis_tlast;
        ud1 <= s_axis_tuser;
        sd1 <= s_axis_tstrb;
    end

    // Per-box combinatorial hit detection
    wire        box_hit    [0:NUM_BOXES-1];
    wire        box_is_ol  [0:NUM_BOXES-1];  // in outline border
    wire [23:0] box_colour [0:NUM_BOXES-1];

    genvar gi;
    generate
        for (gi = 0; gi < NUM_BOXES; gi = gi + 1) begin : BOX_CHK
            wire [10:0] bx = box_x[gi*11+:11];
            wire [10:0] by = box_y[gi*11+:11];
            wire [10:0] bw = box_w[gi*11+:11];
            wire [10:0] bh = box_h[gi*11+:11];
            wire [4:0]  bt = box_thick[gi*5+:5];

            wire in_box = box_enable[gi] &&
                          (hcount >= bx) && (hcount < bx + bw) &&
                          (vcount >= by) && (vcount < by + bh);

            // In outline if within `bt` pixels of any edge
            wire in_ol  = in_box && (
                          (hcount < bx + bt) ||
                          (hcount >= bx + bw - bt) ||
                          (vcount < by + bt) ||
                          (vcount >= by + bh - bt));

            assign box_hit   [gi] = in_box;
            assign box_is_ol [gi] = in_ol && (bt > 0);
            assign box_colour[gi] = box_is_ol[gi] ?
                                    box_ol[gi*24+:24] :
                                    box_bg[gi*24+:24];
        end
    endgenerate

    // Priority mux + output (registered)
    integer pi;
    reg [23:0] out_colour;
    reg        found;

    always @(posedge pclk) begin
        if (!resetn) begin
            m_axis_tvalid <= 0;
        end else begin
            m_axis_tvalid <= vd1;
            m_axis_tlast  <= ld1;
            m_axis_tuser  <= ud1;
            m_axis_tstrb  <= sd1;

            out_colour = pd1;
            found      = 0;
            for (pi = NUM_BOXES-1; pi >= 0; pi = pi - 1) begin
                if (!found && box_hit[pi]) begin
                    out_colour = box_colour[pi];
                    found      = 1;
                end
            end
            m_axis_tdata <= out_colour;
        end
    end

endmodule