`timescale 1ns/1ps
// sprite_v1_0_axi.v
// Textbox generator - replaces sprite IP in existing block design.
// Same module name and ports as sprite IP so no block design changes needed.
//
// 8 textboxes, each with:
//   - Position (x, y)
//   - Size (w, h)
//   - Background colour
//   - Outline colour
//   - Outline thickness (pixels)
//   - Enable flag
//
// Register map (all within 16-bit address space):
//   0x0000 + box*0x20   Textbox registers (8 boxes x 32 bytes)
//     +0x00 ctrl        bit0=enable
//     +0x04 x           [10:0]
//     +0x08 y           [10:0]
//     +0x0C dims        {h[21:11], w[10:0]}
//     +0x10 bg_colour   [23:0] {R[23:16],G[15:8],B[7:0]}
//     +0x14 ol_colour   [23:0] {R[23:16],G[15:8],B[7:0]}
//     +0x18 ol_thick    [4:0] outline thickness in pixels (0=no outline)
//     +0x1C reserved

module sprite_v1_0_axi #(
    parameter NUM_BOXES          = 8,
    parameter C_S_AXI_DATA_WIDTH = 32,
    parameter C_S_AXI_ADDR_WIDTH = 16
)(
    input  wire                             S_AXI_ACLK,
    input  wire                             S_AXI_ARESETN,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]   S_AXI_AWADDR,
    input  wire [2:0]                       S_AXI_AWPROT,
    input  wire                             S_AXI_AWVALID,
    output reg                              S_AXI_AWREADY,
    input  wire [C_S_AXI_DATA_WIDTH-1:0]   S_AXI_WDATA,
    input  wire [C_S_AXI_DATA_WIDTH/8-1:0] S_AXI_WSTRB,
    input  wire                             S_AXI_WVALID,
    output reg                              S_AXI_WREADY,
    output wire [1:0]                       S_AXI_BRESP,
    output reg                              S_AXI_BVALID,
    input  wire                             S_AXI_BREADY,
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]   S_AXI_ARADDR,
    input  wire [2:0]                       S_AXI_ARPROT,
    input  wire                             S_AXI_ARVALID,
    output reg                              S_AXI_ARREADY,
    output reg  [C_S_AXI_DATA_WIDTH-1:0]   S_AXI_RDATA,
    output wire [1:0]                       S_AXI_RRESP,
    output reg                              S_AXI_RVALID,
    input  wire                             S_AXI_RREADY,

    // Box config outputs (to core, quasi-static)
    output wire [NUM_BOXES-1:0]     box_enable,
    output wire [NUM_BOXES*11-1:0]  box_x,
    output wire [NUM_BOXES*11-1:0]  box_y,
    output wire [NUM_BOXES*11-1:0]  box_w,
    output wire [NUM_BOXES*11-1:0]  box_h,
    output wire [NUM_BOXES*24-1:0]  box_bg,
    output wire [NUM_BOXES*24-1:0]  box_ol,
    output wire [NUM_BOXES*5-1:0]   box_thick
);

    assign S_AXI_BRESP = 2'b00;
    assign S_AXI_RRESP = 2'b00;

    // Box registers
    reg        r_enable [0:NUM_BOXES-1];
    reg [10:0] r_x      [0:NUM_BOXES-1];
    reg [10:0] r_y      [0:NUM_BOXES-1];
    reg [10:0] r_w      [0:NUM_BOXES-1];
    reg [10:0] r_h      [0:NUM_BOXES-1];
    reg [23:0] r_bg     [0:NUM_BOXES-1];
    reg [23:0] r_ol     [0:NUM_BOXES-1];
    reg [4:0]  r_thick  [0:NUM_BOXES-1];

    integer ii;
    initial begin
        for (ii = 0; ii < NUM_BOXES; ii = ii + 1) begin
            r_enable[ii] = 0; r_x[ii] = 0; r_y[ii] = 0;
            r_w[ii] = 0; r_h[ii] = 0;
            r_bg[ii] = 24'h1a1a2e; r_ol[ii] = 24'hffffff;
            r_thick[ii] = 5'd2;
        end
    end

    // FSM
    localparam WR_IDLE = 2'd0;
    localparam WR_ADDR = 2'd1;
    localparam WR_DATA = 2'd2;
    localparam WR_RESP = 2'd3;

    reg [1:0]  wr_state;
    reg [15:0] aw_addr;
    reg [31:0] w_data;
    reg        w_valid;
    reg [2:0]  box;
    reg [2:0]  reg_sel;

    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            wr_state <= WR_IDLE;
            S_AXI_AWREADY <= 0; S_AXI_WREADY <= 0; S_AXI_BVALID <= 0;
            aw_addr <= 0; w_data <= 0; w_valid <= 0;
        end else begin
            S_AXI_AWREADY <= 0;
            S_AXI_WREADY  <= 0;

            case (wr_state)
                WR_IDLE: begin
                    S_AXI_BVALID <= 0;
                    if (S_AXI_AWVALID && S_AXI_WVALID) begin
                        S_AXI_AWREADY <= 1; S_AXI_WREADY <= 1;
                        aw_addr <= S_AXI_AWADDR; w_data <= S_AXI_WDATA;
                        w_valid <= 1; wr_state <= WR_ADDR;
                    end else if (S_AXI_AWVALID) begin
                        S_AXI_AWREADY <= 1;
                        aw_addr <= S_AXI_AWADDR; w_valid <= 0;
                        wr_state <= WR_ADDR;
                    end else if (S_AXI_WVALID) begin
                        S_AXI_WREADY <= 1;
                        w_data <= S_AXI_WDATA; wr_state <= WR_DATA;
                    end
                end

                WR_ADDR: begin
                    if (w_valid) wr_state <= WR_RESP;
                    else if (S_AXI_WVALID) begin
                        S_AXI_WREADY <= 1;
                        w_data <= S_AXI_WDATA; wr_state <= WR_RESP;
                    end
                end

                WR_DATA: begin
                    if (S_AXI_AWVALID) begin
                        S_AXI_AWREADY <= 1;
                        aw_addr <= S_AXI_AWADDR; w_valid <= 1;
                        wr_state <= WR_ADDR;
                    end
                end

                WR_RESP: begin
                    if (!S_AXI_BVALID) begin
                        S_AXI_BVALID <= 1;
                        // box = addr[7:5], reg_sel = addr[4:2]
                        box     = aw_addr[7:5];
                        reg_sel = aw_addr[4:2];
                        if (box < NUM_BOXES) begin
                            case (reg_sel)
                                3'd0: r_enable[box] <= w_data[0];
                                3'd1: r_x[box]      <= w_data[10:0];
                                3'd2: r_y[box]      <= w_data[10:0];
                                3'd3: begin
                                    r_w[box] <= w_data[10:0];
                                    r_h[box] <= w_data[21:11];
                                end
                                3'd4: r_bg[box]    <= w_data[23:0];
                                3'd5: r_ol[box]    <= w_data[23:0];
                                3'd6: r_thick[box] <= w_data[4:0];
                            endcase
                        end
                    end
                    if (S_AXI_BREADY && S_AXI_BVALID) begin
                        S_AXI_BVALID <= 0; wr_state <= WR_IDLE;
                    end
                end
            endcase
        end
    end

    // AXI read
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            S_AXI_ARREADY<=0; S_AXI_RVALID<=0; S_AXI_RDATA<=0;
        end else begin
            if (S_AXI_ARVALID && !S_AXI_ARREADY && !S_AXI_RVALID) begin
                S_AXI_ARREADY <= 1;
                begin : RD
                    reg [2:0] b; reg [2:0] rs;
                    b  = S_AXI_ARADDR[7:5];
                    rs = S_AXI_ARADDR[4:2];
                    if (b < NUM_BOXES) case (rs)
                        3'd0: S_AXI_RDATA <= {31'd0, r_enable[b]};
                        3'd1: S_AXI_RDATA <= {21'd0, r_x[b]};
                        3'd2: S_AXI_RDATA <= {21'd0, r_y[b]};
                        3'd3: S_AXI_RDATA <= {r_h[b], r_w[b]};
                        3'd4: S_AXI_RDATA <= {8'd0, r_bg[b]};
                        3'd5: S_AXI_RDATA <= {8'd0, r_ol[b]};
                        3'd6: S_AXI_RDATA <= {27'd0, r_thick[b]};
                        default: S_AXI_RDATA <= 32'd0;
                    endcase
                    else S_AXI_RDATA <= 32'd0;
                end
                S_AXI_RVALID <= 1;
            end else begin
                S_AXI_ARREADY <= 0;
                if (S_AXI_RVALID && S_AXI_RREADY) S_AXI_RVALID <= 0;
            end
        end
    end

    // Flatten outputs
    genvar s;
    generate
        for (s = 0; s < NUM_BOXES; s = s + 1) begin : BOX_OUT
            assign box_enable[s]        = r_enable[s];
            assign box_x     [s*11+:11] = r_x[s];
            assign box_y     [s*11+:11] = r_y[s];
            assign box_w     [s*11+:11] = r_w[s];
            assign box_h     [s*11+:11] = r_h[s];
            assign box_bg    [s*24+:24] = r_bg[s];
            assign box_ol    [s*24+:24] = r_ol[s];
            assign box_thick [s*5+:5]   = r_thick[s];
        end
    endgenerate

endmodule