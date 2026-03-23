`timescale 1 ns / 1 ps

// AXI4-Stream Video Checkerboard Generator
//
// Generates a checkerboard pattern conforming to the Xilinx AXI4-Stream
// Video protocol required by v_axi4s_vid_out (slave timing mode):
//
//   TUSER = 1 only on the FIRST pixel of the FIRST line (Start Of Frame)
//           and only when TVALID=1. It is high for exactly one accepted
//           transaction (one clock where TVALID & TREADY are both high).
//
//   TLAST = 1 on the LAST pixel of every line (end of line).
//           Also high for exactly one accepted transaction per line.
//
//   TVALID = always 1 after reset (we always have a pixel to send).
//
// The pixel counters only advance when a handshake fires (TVALID & TREADY).
// This means back-pressure from downstream is fully handled.

module axis_checkerboard_v1_0_M00_AXIS #
(
    parameter integer C_M_AXIS_TDATA_WIDTH = 24,
    parameter integer C_M_START_COUNT      = 32,
    parameter integer H_ACTIVE             = 1280,
    parameter integer V_ACTIVE             = 720,
    parameter integer TILE_SHIFT           = 5       // tile size = 2^TILE_SHIFT
)
(
    input  wire                              M_AXIS_ACLK,
    input  wire                              M_AXIS_ARESETN,

    output wire                              M_AXIS_TVALID,
    output wire [C_M_AXIS_TDATA_WIDTH-1:0]   M_AXIS_TDATA,
    output wire [(C_M_AXIS_TDATA_WIDTH/8)-1:0] M_AXIS_TSTRB,
    output wire                              M_AXIS_TLAST,
    output wire                              M_AXIS_TUSER,
    input  wire                              M_AXIS_TREADY,
    output wire [10:0] hcount_out,
    output wire [10:0] vcount_out
);

    // -----------------------------------------------------------------------
    // Pixel counters
    // -----------------------------------------------------------------------
    reg [15:0] hcount;   // 0 .. H_ACTIVE-1
    reg [15:0] vcount;   // 0 .. V_ACTIVE-1

    // Handshake fires when downstream accepts our data
    wire fire = M_AXIS_TVALID & M_AXIS_TREADY;

    // Frame counter
    reg [7:0] frame_count;
    
    always @(posedge M_AXIS_ACLK) begin
        if (!M_AXIS_ARESETN) begin
            hcount      <= 16'd0;
            vcount      <= 16'd0;
            frame_count <= 8'd0;
        end else if (fire) begin
            if (hcount == (H_ACTIVE - 1)) begin
                hcount <= 16'd0;
                if (vcount == (V_ACTIVE - 1)) begin
                    vcount      <= 16'd0;
                    frame_count <= frame_count + 8'd1;
                end else begin
                    vcount <= vcount + 16'd1;
                end
            end else begin
                hcount <= hcount + 16'd1;
            end
        end
    end
    
    // XOR frame_count bit into tile to flip pattern every N frames
    // frame_count[2] flips every 4 frames, [3] every 8, [4] every 16 etc
    wire tile_bit = ((hcount >> TILE_SHIFT) ^ (vcount >> TILE_SHIFT) ^ frame_count[3]) & 1'b1;
    wire [23:0] rgb = tile_bit ? 24'hFFFFFF : 24'h202020;
    
    // -----------------------------------------------------------------------
    // AXI4-Stream outputs - all combinatorial, no extra pipeline stage
    // -----------------------------------------------------------------------

    // Always valid: we always have a pixel ready
    assign M_AXIS_TVALID = M_AXIS_ARESETN;   // deassert only during reset

    // Pixel data
    assign M_AXIS_TDATA  = (C_M_AXIS_TDATA_WIDTH >= 24)
                           ? {{(C_M_AXIS_TDATA_WIDTH-24){1'b0}}, rgb}
                           : {C_M_AXIS_TDATA_WIDTH{1'b0}};

    // All byte strobes active
    assign M_AXIS_TSTRB  = {(C_M_AXIS_TDATA_WIDTH/8){1'b1}};

    // TLAST: high on the last pixel of every line
    assign M_AXIS_TLAST  = (hcount == (H_ACTIVE - 1));

    // TUSER: high ONLY on pixel (0,0) - Start Of Frame
    // Because counters only advance on fire, this is stable while waiting
    // for TREADY, and goes low as soon as the SOF pixel is accepted.
    assign M_AXIS_TUSER  = (hcount == 16'd0) && (vcount == 16'd0);
    
    assign hcount_out = hcount[10:0];
    assign vcount_out = vcount[10:0];

endmodule