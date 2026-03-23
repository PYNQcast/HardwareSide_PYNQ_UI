`timescale 1 ns / 1 ps

// overlay_v1_0_axi.v - AXI4-Lite register file
// Simplified: text strings + flat fill bars only.
// Boxes removed - sprites handle all decorative framing.
//
// Address map:
//
//   Texts (16, stride 0x40): 0x000 - 0x3FF
//     +0x00: ctrl    {enabled(1), len[5:0]}
//     +0x04: x       absolute screen x [10:0]
//     +0x08: y       absolute screen y [10:0]
//     +0x0C: colour  [23:0]
//     +0x10..+0x2C:  string data (8 words x 4 chars = 32 chars max)
//
//   Bars (4, stride 0x20): 0x400 - 0x47F
//     +0x00: ctrl    {enabled(1)}
//     +0x04: x       [10:0]
//     +0x08: y       [10:0]
//     +0x0C: w       total bar width [10:0]
//     +0x10: h       bar height [10:0]
//     +0x14: fill    fill colour [23:0]
//     +0x18: amount  fill amount 0-1023 (out of 1023 = 100%)
//
//   Font BRAM: 0x600
//     96 chars x 16 bytes = 1536 bytes
//     Font byte N at AXI address 0x600 + N*4

module overlay_v1_0_axi #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 16,
    parameter integer NUM_TEXTS          = 16,
    parameter integer NUM_BARS           = 4,
    parameter integer TEXT_BITS          = 320,
    parameter integer BAR_BITS           = 80
)(
    input  wire                              S_AXI_ACLK,
    input  wire                              S_AXI_ARESETN,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]    S_AXI_AWADDR,
    input  wire [2:0]                        S_AXI_AWPROT,
    input  wire                              S_AXI_AWVALID,
    output reg                               S_AXI_AWREADY,
    input  wire [C_S_AXI_DATA_WIDTH-1:0]    S_AXI_WDATA,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input  wire                              S_AXI_WVALID,
    output reg                               S_AXI_WREADY,
    output wire [1:0]                        S_AXI_BRESP,
    output reg                               S_AXI_BVALID,
    input  wire                              S_AXI_BREADY,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]    S_AXI_ARADDR,
    input  wire [2:0]                        S_AXI_ARPROT,
    input  wire                              S_AXI_ARVALID,
    output reg                               S_AXI_ARREADY,
    output reg  [C_S_AXI_DATA_WIDTH-1:0]    S_AXI_RDATA,
    output wire [1:0]                        S_AXI_RRESP,
    output reg                               S_AXI_RVALID,
    input  wire                              S_AXI_RREADY,

    output wire [NUM_TEXTS*TEXT_BITS-1:0]   text_data,
    output wire [NUM_BARS*BAR_BITS-1:0]     bar_data,

    // Font BRAM read port (pixel clock domain)
    input  wire                              pixel_clk,
    input  wire [11:0]                       font_addr,
    output reg  [7:0]                        font_data
);

    // ?? Text registers ??
    reg [31:0] txt_ctrl   [0:NUM_TEXTS-1];
    reg [31:0] txt_x      [0:NUM_TEXTS-1];
    reg [31:0] txt_y      [0:NUM_TEXTS-1];
    reg [31:0] txt_colour [0:NUM_TEXTS-1];
    reg [31:0] txt_str    [0:NUM_TEXTS-1][0:7];

    // ?? Bar registers ??
    reg [31:0] bar_ctrl   [0:NUM_BARS-1];
    reg [31:0] bar_x      [0:NUM_BARS-1];
    reg [31:0] bar_y      [0:NUM_BARS-1];
    reg [31:0] bar_w      [0:NUM_BARS-1];
    reg [31:0] bar_h      [0:NUM_BARS-1];
    reg [31:0] bar_fill   [0:NUM_BARS-1];
    reg [31:0] bar_amount [0:NUM_BARS-1];  // 0-1023

    // ?? Font BRAM ??
    (* ram_style = "distributed" *)
    reg [7:0] font_bram [0:1535];

    always @(posedge pixel_clk)
        font_data <= font_bram[font_addr];

    // ?? Pack text_data bus ??
    // TEXT_BITS=320 per text:
    //   [0]       enabled
    //   [6:1]     len
    //   [17:7]    x
    //   [28:18]   y
    //   [52:29]   colour [23:0]
    //   [54:53]   unused
    //   [310:55]  string [255:0]
    //   [319:311] unused
    genvar ti;
    generate
        for (ti = 0; ti < NUM_TEXTS; ti = ti + 1) begin : pack_txt
            assign text_data[ti*TEXT_BITS +: TEXT_BITS] = {
                9'd0,
                txt_str[ti][7], txt_str[ti][6],
                txt_str[ti][5], txt_str[ti][4],
                txt_str[ti][3], txt_str[ti][2],
                txt_str[ti][1], txt_str[ti][0],
                2'd0,
                txt_colour[ti][23:0],
                txt_y[ti][10:0],
                txt_x[ti][10:0],
                txt_ctrl[ti][5:0],
                txt_ctrl[ti][6]
            };
        end
    endgenerate

    // ?? Pack bar_data bus ??
    // BAR_BITS=80 per bar:
    //   [0]       enabled
    //   [11:1]    x
    //   [22:12]   y
    //   [33:23]   w
    //   [44:34]   h
    //   [68:45]   fill colour [23:0]
    //   [78:69]   amount [9:0]  (0-1023)
    //   [79]      unused
    genvar bi;
    generate
        for (bi = 0; bi < NUM_BARS; bi = bi + 1) begin : pack_bar
            assign bar_data[bi*BAR_BITS +: BAR_BITS] = {
                1'd0,
                bar_amount[bi][9:0],
                bar_fill[bi][23:0],
                bar_h[bi][10:0],
                bar_w[bi][10:0],
                bar_y[bi][10:0],
                bar_x[bi][10:0],
                bar_ctrl[bi][0]
            };
        end
    endgenerate

    // ?? AXI write ??
    assign S_AXI_BRESP = 2'b00;
    assign S_AXI_RRESP = 2'b00;

    reg [C_S_AXI_ADDR_WIDTH-1:0] axi_awaddr;

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) S_AXI_AWREADY <= 0;
        else if (!S_AXI_AWREADY && S_AXI_AWVALID && S_AXI_WVALID) begin
            S_AXI_AWREADY <= 1; axi_awaddr <= S_AXI_AWADDR;
        end else S_AXI_AWREADY <= 0;
    end

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) S_AXI_WREADY <= 0;
        else if (!S_AXI_WREADY && S_AXI_WVALID && S_AXI_AWVALID) S_AXI_WREADY <= 1;
        else S_AXI_WREADY <= 0;
    end

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) S_AXI_BVALID <= 0;
        else if (S_AXI_AWREADY && S_AXI_AWVALID && S_AXI_WREADY && S_AXI_WVALID)
            S_AXI_BVALID <= 1;
        else if (S_AXI_BREADY) S_AXI_BVALID <= 0;
    end

    wire wr_en = S_AXI_WREADY && S_AXI_WVALID && S_AXI_AWREADY && S_AXI_AWVALID;

    function [31:0] apply_strobe;
        input [31:0] cur; input [31:0] wdat; input [3:0] wstrb;
        begin
            apply_strobe[7:0]   = wstrb[0] ? wdat[7:0]   : cur[7:0];
            apply_strobe[15:8]  = wstrb[1] ? wdat[15:8]  : cur[15:8];
            apply_strobe[23:16] = wstrb[2] ? wdat[23:16] : cur[23:16];
            apply_strobe[31:24] = wstrb[3] ? wdat[31:24] : cur[31:24];
        end
    endfunction

    integer i, j;
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            for (i = 0; i < NUM_TEXTS; i = i + 1) begin
                txt_ctrl[i] <= 0; txt_x[i] <= 0; txt_y[i] <= 0;
                txt_colour[i] <= 32'hFFFFFF;
                for (j = 0; j < 8; j = j + 1) txt_str[i][j] <= 0;
            end
            for (i = 0; i < NUM_BARS; i = i + 1) begin
                bar_ctrl[i] <= 0; bar_x[i] <= 0; bar_y[i] <= 0;
                bar_w[i] <= 0; bar_h[i] <= 0;
                bar_fill[i] <= 32'hFFFFFF; bar_amount[i] <= 0;
            end
        end else if (wr_en) begin

            if (axi_awaddr >= 16'h0600) begin
                // Font BRAM
                font_bram[(axi_awaddr - 16'h0600) >> 2] <= S_AXI_WDATA[7:0];

            end else if (axi_awaddr >= 16'h0400) begin
                // Bars: base 0x400, stride 0x20
                begin : bar_wr
                    reg [1:0] bid;
                    bid = (axi_awaddr - 16'h0400) >> 5;
                    if (bid < NUM_BARS) begin
                        case (axi_awaddr[4:2])
                            3'h0: bar_ctrl[bid]   <= apply_strobe(bar_ctrl[bid],   S_AXI_WDATA, S_AXI_WSTRB);
                            3'h1: bar_x[bid]      <= apply_strobe(bar_x[bid],      S_AXI_WDATA, S_AXI_WSTRB);
                            3'h2: bar_y[bid]      <= apply_strobe(bar_y[bid],      S_AXI_WDATA, S_AXI_WSTRB);
                            3'h3: bar_w[bid]      <= apply_strobe(bar_w[bid],      S_AXI_WDATA, S_AXI_WSTRB);
                            3'h4: bar_h[bid]      <= apply_strobe(bar_h[bid],      S_AXI_WDATA, S_AXI_WSTRB);
                            3'h5: bar_fill[bid]   <= apply_strobe(bar_fill[bid],   S_AXI_WDATA, S_AXI_WSTRB);
                            3'h6: bar_amount[bid] <= apply_strobe(bar_amount[bid], S_AXI_WDATA, S_AXI_WSTRB);
                            default: ;
                        endcase
                    end
                end

            end else begin
                // Texts: base 0x000, stride 0x40
                begin : txt_wr
                    reg [3:0] tid;
                    tid = (axi_awaddr) >> 6;
                    if (tid < NUM_TEXTS) begin
                        case (axi_awaddr[5:2])
                            4'h0: txt_ctrl[tid]   <= apply_strobe(txt_ctrl[tid],   S_AXI_WDATA, S_AXI_WSTRB);
                            4'h1: txt_x[tid]      <= apply_strobe(txt_x[tid],      S_AXI_WDATA, S_AXI_WSTRB);
                            4'h2: txt_y[tid]      <= apply_strobe(txt_y[tid],      S_AXI_WDATA, S_AXI_WSTRB);
                            4'h3: txt_colour[tid] <= apply_strobe(txt_colour[tid], S_AXI_WDATA, S_AXI_WSTRB);
                            4'h4: txt_str[tid][0] <= apply_strobe(txt_str[tid][0], S_AXI_WDATA, S_AXI_WSTRB);
                            4'h5: txt_str[tid][1] <= apply_strobe(txt_str[tid][1], S_AXI_WDATA, S_AXI_WSTRB);
                            4'h6: txt_str[tid][2] <= apply_strobe(txt_str[tid][2], S_AXI_WDATA, S_AXI_WSTRB);
                            4'h7: txt_str[tid][3] <= apply_strobe(txt_str[tid][3], S_AXI_WDATA, S_AXI_WSTRB);
                            4'h8: txt_str[tid][4] <= apply_strobe(txt_str[tid][4], S_AXI_WDATA, S_AXI_WSTRB);
                            4'h9: txt_str[tid][5] <= apply_strobe(txt_str[tid][5], S_AXI_WDATA, S_AXI_WSTRB);
                            4'hA: txt_str[tid][6] <= apply_strobe(txt_str[tid][6], S_AXI_WDATA, S_AXI_WSTRB);
                            4'hB: txt_str[tid][7] <= apply_strobe(txt_str[tid][7], S_AXI_WDATA, S_AXI_WSTRB);
                            default: ;
                        endcase
                    end
                end
            end
        end
    end

    // ?? AXI read ??
    reg [C_S_AXI_ADDR_WIDTH-1:0] axi_araddr;

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            S_AXI_ARREADY <= 0; S_AXI_RVALID <= 0; S_AXI_RDATA <= 0;
        end else begin
            if (S_AXI_ARVALID && !S_AXI_ARREADY) begin
                S_AXI_ARREADY <= 1; axi_araddr <= S_AXI_ARADDR;
            end else S_AXI_ARREADY <= 0;

            if (S_AXI_ARREADY && S_AXI_ARVALID && !S_AXI_RVALID) begin
                S_AXI_RVALID <= 1;
                begin : rd_blk
                    reg [3:0] rid;
                    reg [1:0] bid;
                    if (axi_araddr >= 16'h0400 && axi_araddr < 16'h0600) begin
                        bid = (axi_araddr - 16'h0400) >> 5;
                        if (bid < NUM_BARS) begin
                            case (axi_araddr[4:2])
                                3'h0: S_AXI_RDATA <= bar_ctrl[bid];
                                3'h1: S_AXI_RDATA <= bar_x[bid];
                                3'h2: S_AXI_RDATA <= bar_y[bid];
                                3'h3: S_AXI_RDATA <= bar_w[bid];
                                3'h4: S_AXI_RDATA <= bar_h[bid];
                                3'h5: S_AXI_RDATA <= bar_fill[bid];
                                3'h6: S_AXI_RDATA <= bar_amount[bid];
                                default: S_AXI_RDATA <= 0;
                            endcase
                        end else S_AXI_RDATA <= 0;
                    end else if (axi_araddr < 16'h0400) begin
                        rid = axi_araddr >> 6;
                        if (rid < NUM_TEXTS) begin
                            case (axi_araddr[5:2])
                                4'h0: S_AXI_RDATA <= txt_ctrl[rid];
                                4'h1: S_AXI_RDATA <= txt_x[rid];
                                4'h2: S_AXI_RDATA <= txt_y[rid];
                                4'h3: S_AXI_RDATA <= txt_colour[rid];
                                4'h4: S_AXI_RDATA <= txt_str[rid][0];
                                4'h5: S_AXI_RDATA <= txt_str[rid][1];
                                4'h6: S_AXI_RDATA <= txt_str[rid][2];
                                4'h7: S_AXI_RDATA <= txt_str[rid][3];
                                4'h8: S_AXI_RDATA <= txt_str[rid][4];
                                4'h9: S_AXI_RDATA <= txt_str[rid][5];
                                4'hA: S_AXI_RDATA <= txt_str[rid][6];
                                4'hB: S_AXI_RDATA <= txt_str[rid][7];
                                default: S_AXI_RDATA <= 0;
                            endcase
                        end else S_AXI_RDATA <= 0;
                    end else S_AXI_RDATA <= 0;
                end
            end else if (S_AXI_RVALID && S_AXI_RREADY)
                S_AXI_RVALID <= 0;
        end
    end

endmodule