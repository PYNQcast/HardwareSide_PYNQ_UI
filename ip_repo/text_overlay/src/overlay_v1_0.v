`timescale 1 ns / 1 ps

// overlay_v1_0.v - Top level wrapper
// 16 text strings + 4 flat fill bars
// Boxes removed - sprites handle all decorative framing

module overlay_v1_0 #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 16,
    parameter integer C_AXIS_TDATA_WIDTH = 24,
    parameter integer NUM_TEXTS          = 16,
    parameter integer NUM_BARS           = 4
)(
    // AXI4-Stream Slave (pixel clock domain)
    input  wire                                s_axis_aclk,
    input  wire                                s_axis_aresetn,
    input  wire                                s_axis_tvalid,
    input  wire [C_AXIS_TDATA_WIDTH-1:0]       s_axis_tdata,
    input  wire [(C_AXIS_TDATA_WIDTH/8)-1:0]   s_axis_tstrb,
    input  wire                                s_axis_tlast,
    input  wire                                s_axis_tuser,
    output wire                                s_axis_tready,

    // AXI4-Stream Master
    output wire                                m_axis_tvalid,
    output wire [C_AXIS_TDATA_WIDTH-1:0]       m_axis_tdata,
    output wire [(C_AXIS_TDATA_WIDTH/8)-1:0]   m_axis_tstrb,
    output wire                                m_axis_tlast,
    output wire                                m_axis_tuser,
    input  wire                                m_axis_tready,

    // AXI4-Lite Slave (AXI clock domain)
    input  wire                                s_axi_aclk,
    input  wire                                s_axi_aresetn,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]       s_axi_awaddr,
    input  wire [2:0]                          s_axi_awprot,
    input  wire                                s_axi_awvalid,
    output wire                                s_axi_awready,
    input  wire [C_S_AXI_DATA_WIDTH-1:0]       s_axi_wdata,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0]   s_axi_wstrb,
    input  wire                                s_axi_wvalid,
    output wire                                s_axi_wready,
    output wire [1:0]                          s_axi_bresp,
    output wire                                s_axi_bvalid,
    input  wire                                s_axi_bready,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]       s_axi_araddr,
    input  wire [2:0]                          s_axi_arprot,
    input  wire                                s_axi_arvalid,
    output wire                                s_axi_arready,
    output wire [C_S_AXI_DATA_WIDTH-1:0]       s_axi_rdata,
    output wire [1:0]                          s_axi_rresp,
    output wire                                s_axi_rvalid,
    input  wire                                s_axi_rready
);

    // TEXT_BITS=320: enabled(1) len(6) x(11) y(11) colour(24) unused(2) string(256) unused(9)
    // BAR_BITS=80:   enabled(1) x(11) y(11) w(11) h(11) fill(24) amount(10) unused(1)
    localparam TEXT_BITS = 320;
    localparam BAR_BITS  = 80;

    wire [NUM_TEXTS*TEXT_BITS-1:0] text_data;
    wire [NUM_BARS*BAR_BITS-1:0]   bar_data;

    wire [11:0] font_addr;
    wire [7:0]  font_data;

    overlay_v1_0_axi #(
        .C_S_AXI_DATA_WIDTH(C_S_AXI_DATA_WIDTH),
        .C_S_AXI_ADDR_WIDTH(C_S_AXI_ADDR_WIDTH),
        .NUM_TEXTS(NUM_TEXTS),
        .NUM_BARS (NUM_BARS),
        .TEXT_BITS(TEXT_BITS),
        .BAR_BITS (BAR_BITS)
    ) axi_inst (
        .S_AXI_ACLK   (s_axi_aclk),
        .S_AXI_ARESETN(s_axi_aresetn),
        .S_AXI_AWADDR (s_axi_awaddr),
        .S_AXI_AWPROT (s_axi_awprot),
        .S_AXI_AWVALID(s_axi_awvalid),
        .S_AXI_AWREADY(s_axi_awready),
        .S_AXI_WDATA  (s_axi_wdata),
        .S_AXI_WSTRB  (s_axi_wstrb),
        .S_AXI_WVALID (s_axi_wvalid),
        .S_AXI_WREADY (s_axi_wready),
        .S_AXI_BRESP  (s_axi_bresp),
        .S_AXI_BVALID (s_axi_bvalid),
        .S_AXI_BREADY (s_axi_bready),
        .S_AXI_ARADDR (s_axi_araddr),
        .S_AXI_ARPROT (s_axi_arprot),
        .S_AXI_ARVALID(s_axi_arvalid),
        .S_AXI_ARREADY(s_axi_arready),
        .S_AXI_RDATA  (s_axi_rdata),
        .S_AXI_RRESP  (s_axi_rresp),
        .S_AXI_RVALID (s_axi_rvalid),
        .S_AXI_RREADY (s_axi_rready),
        .text_data    (text_data),
        .bar_data     (bar_data),
        .pixel_clk    (s_axis_aclk),
        .font_addr    (font_addr),
        .font_data    (font_data)
    );

    overlay_v1_0_core #(
        .C_AXIS_TDATA_WIDTH(C_AXIS_TDATA_WIDTH),
        .NUM_TEXTS(NUM_TEXTS),
        .NUM_BARS (NUM_BARS),
        .TEXT_BITS(TEXT_BITS),
        .BAR_BITS (BAR_BITS)
    ) core_inst (
        .aclk         (s_axis_aclk),
        .aresetn      (s_axis_aresetn),
        .s_tvalid     (s_axis_tvalid),
        .s_tdata      (s_axis_tdata),
        .s_tstrb      (s_axis_tstrb),
        .s_tlast      (s_axis_tlast),
        .s_tuser      (s_axis_tuser),
        .s_tready     (s_axis_tready),
        .m_tvalid     (m_axis_tvalid),
        .m_tdata      (m_axis_tdata),
        .m_tstrb      (m_axis_tstrb),
        .m_tlast      (m_axis_tlast),
        .m_tuser      (m_axis_tuser),
        .m_tready     (m_axis_tready),
        .text_data    (text_data),
        .bar_data     (bar_data),
        .font_addr    (font_addr),
        .font_data    (font_data)
    );

endmodule