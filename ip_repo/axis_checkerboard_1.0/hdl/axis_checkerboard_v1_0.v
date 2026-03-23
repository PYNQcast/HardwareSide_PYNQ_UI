`timescale 1 ns / 1 ps

module axis_checkerboard_v1_0 #
(
    parameter integer C_M00_AXIS_TDATA_WIDTH = 24,
    parameter integer C_M00_AXIS_START_COUNT = 32
)
(
    input  wire                               m00_axis_aclk,
    input  wire                               m00_axis_aresetn,
    output wire                               m00_axis_tvalid,
    output wire [C_M00_AXIS_TDATA_WIDTH-1:0]  m00_axis_tdata,
    output wire [(C_M00_AXIS_TDATA_WIDTH/8)-1:0] m00_axis_tstrb,
    output wire                               m00_axis_tlast,
    output wire                               m00_axis_tuser,
    input  wire                               m00_axis_tready,
    
    // Debug outputs
    output wire dbg_tvalid,
    output wire dbg_tlast,
    output wire dbg_tuser,
    output wire dbg_tready,
    output wire [10:0] hcount_out,
    output wire [10:0] vcount_out   
);

    axis_checkerboard_v1_0_M00_AXIS #
    (
        .C_M_AXIS_TDATA_WIDTH(C_M00_AXIS_TDATA_WIDTH),
        .C_M_START_COUNT     (C_M00_AXIS_START_COUNT),
        .H_ACTIVE            (1280),
        .V_ACTIVE            (720),
        .TILE_SHIFT          (5)
    )
    inst
    (
        .M_AXIS_ACLK   (m00_axis_aclk),
        .M_AXIS_ARESETN(m00_axis_aresetn),
        .M_AXIS_TVALID (m00_axis_tvalid),
        .M_AXIS_TDATA  (m00_axis_tdata),
        .M_AXIS_TSTRB  (m00_axis_tstrb),
        .M_AXIS_TLAST  (m00_axis_tlast),
        .M_AXIS_TUSER  (m00_axis_tuser),
        .M_AXIS_TREADY (m00_axis_tready),
        .hcount_out(hcount_out),
        .vcount_out(vcount_out)
    );

    assign dbg_tvalid = m00_axis_tvalid;
    assign dbg_tlast  = m00_axis_tlast;
    assign dbg_tuser  = m00_axis_tuser;
    assign dbg_tready = m00_axis_tready;

endmodule