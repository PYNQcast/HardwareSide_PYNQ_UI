`timescale 1ns/1ps
// sprite_v1_0.v - Textbox compositor top level
// Same ports as sprite IP - drop-in replacement, no block design changes.

module sprite_v1_0 #(
    parameter NUM_BOXES          = 8,
    parameter C_S_AXI_DATA_WIDTH = 32,
    parameter C_S_AXI_ADDR_WIDTH = 16
)(
    input  wire        s_axi_aclk,
    input  wire        s_axi_aresetn,
    input  wire [15:0] s_axi_awaddr,
    input  wire [2:0]  s_axi_awprot,
    input  wire        s_axi_awvalid,
    output wire        s_axi_awready,
    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output wire        s_axi_wready,
    output wire [1:0]  s_axi_bresp,
    output wire        s_axi_bvalid,
    input  wire        s_axi_bready,
    input  wire [15:0] s_axi_araddr,
    input  wire [2:0]  s_axi_arprot,
    input  wire        s_axi_arvalid,
    output wire        s_axi_arready,
    output wire [31:0] s_axi_rdata,
    output wire [1:0]  s_axi_rresp,
    output wire        s_axi_rvalid,
    input  wire        s_axi_rready,

    input  wire        pclk,
    input  wire        presetn,
    input  wire [10:0] hcount,
    input  wire [10:0] vcount,

    input  wire [23:0] s_axis_tdata,
    input  wire        s_axis_tvalid,
    input  wire        s_axis_tlast,
    input  wire        s_axis_tuser,
    input  wire [2:0]  s_axis_tstrb,
    output wire        s_axis_tready,
    output wire [23:0] m_axis_tdata,
    output wire        m_axis_tvalid,
    output wire        m_axis_tlast,
    output wire        m_axis_tuser,
    output wire [2:0]  m_axis_tstrb,
    input  wire        m_axis_tready
);

    wire [NUM_BOXES-1:0]    w_enable;
    wire [NUM_BOXES*11-1:0] w_x, w_y, w_w, w_h;
    wire [NUM_BOXES*24-1:0] w_bg, w_ol;
    wire [NUM_BOXES*5-1:0]  w_thick;

    sprite_v1_0_axi #(
        .NUM_BOXES(NUM_BOXES)
    ) u_axi (
        .S_AXI_ACLK   (s_axi_aclk),    .S_AXI_ARESETN(s_axi_aresetn),
        .S_AXI_AWADDR (s_axi_awaddr),   .S_AXI_AWPROT (s_axi_awprot),
        .S_AXI_AWVALID(s_axi_awvalid),  .S_AXI_AWREADY(s_axi_awready),
        .S_AXI_WDATA  (s_axi_wdata),    .S_AXI_WSTRB  (s_axi_wstrb),
        .S_AXI_WVALID (s_axi_wvalid),   .S_AXI_WREADY (s_axi_wready),
        .S_AXI_BRESP  (s_axi_bresp),    .S_AXI_BVALID (s_axi_bvalid),
        .S_AXI_BREADY (s_axi_bready),
        .S_AXI_ARADDR (s_axi_araddr),   .S_AXI_ARPROT (s_axi_arprot),
        .S_AXI_ARVALID(s_axi_arvalid),  .S_AXI_ARREADY(s_axi_arready),
        .S_AXI_RDATA  (s_axi_rdata),    .S_AXI_RRESP  (s_axi_rresp),
        .S_AXI_RVALID (s_axi_rvalid),   .S_AXI_RREADY (s_axi_rready),
        .box_enable(w_enable),
        .box_x(w_x), .box_y(w_y), .box_w(w_w), .box_h(w_h),
        .box_bg(w_bg), .box_ol(w_ol), .box_thick(w_thick)
    );

    sprite_v1_0_core #(
        .NUM_BOXES(NUM_BOXES)
    ) u_core (
        .pclk(pclk), .resetn(presetn),
        .hcount(hcount), .vcount(vcount),
        .s_axis_tdata (s_axis_tdata),  .s_axis_tvalid(s_axis_tvalid),
        .s_axis_tlast (s_axis_tlast),  .s_axis_tuser (s_axis_tuser),
        .s_axis_tstrb (s_axis_tstrb),  .s_axis_tready(s_axis_tready),
        .m_axis_tdata (m_axis_tdata),  .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tlast (m_axis_tlast),  .m_axis_tuser (m_axis_tuser),
        .m_axis_tstrb (m_axis_tstrb),  .m_axis_tready(m_axis_tready),
        .box_enable(w_enable),
        .box_x(w_x), .box_y(w_y), .box_w(w_w), .box_h(w_h),
        .box_bg(w_bg), .box_ol(w_ol), .box_thick(w_thick)
    );

endmodule