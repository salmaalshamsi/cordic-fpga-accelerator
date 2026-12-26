
`timescale 1ns / 1ps

module cordic_axi_slave_lite_v1_0_S00_AXI #(
    parameter integer C_S_AXI_DATA_WIDTH = 32,
    parameter integer C_S_AXI_ADDR_WIDTH = 6
)(
    input wire S_AXI_ACLK,
    input wire S_AXI_ARESETN,

    input wire [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_AWADDR,
    input wire [2:0] S_AXI_AWPROT,
    input wire S_AXI_AWVALID,
    output wire S_AXI_AWREADY,

    input wire [C_S_AXI_DATA_WIDTH-1:0] S_AXI_WDATA,
    input wire [(C_S_AXI_DATA_WIDTH/8)-1:0] S_AXI_WSTRB,
    input wire S_AXI_WVALID,
    output wire S_AXI_WREADY,

    output wire [1:0] S_AXI_BRESP,
    output reg S_AXI_BVALID,
    input wire S_AXI_BREADY,

    input wire [C_S_AXI_ADDR_WIDTH-1:0] S_AXI_ARADDR,
    input wire [2:0] S_AXI_ARPROT,
    input wire S_AXI_ARVALID,
    output wire S_AXI_ARREADY,

    output reg [C_S_AXI_DATA_WIDTH-1:0] S_AXI_RDATA,
    output wire [1:0] S_AXI_RRESP,
    output reg S_AXI_RVALID,
    input wire S_AXI_RREADY,

    output wire dbg_start,
    output wire dbg_busy,
    output wire dbg_done,
    output wire [31:0] dbg_x,
    output wire [31:0] dbg_y);

    // CORDIC input registers
    reg signed [31:0] x_input;
    reg signed [31:0] y_input;
    reg signed [31:0] angle_input;

    // CORDIC control and status
    reg start_pulse;
    reg done_sticky;

    wire busy;
    wire done;

    wire signed [31:0] x_output;
    wire signed [31:0] y_output;
    wire signed [31:0] angle_output;
    wire [31:0] cycle_count;

    // AXI write channel buffers
    reg aw_pending;
    reg w_pending;

    reg [C_S_AXI_ADDR_WIDTH-1:0] awaddr_reg;
    reg [C_S_AXI_DATA_WIDTH-1:0] wdata_reg;
    reg [(C_S_AXI_DATA_WIDTH/8)-1:0] wstrb_reg;

    integer i;

    wire busy_status;
    assign busy_status = busy | start_pulse;

    assign S_AXI_AWREADY =
        S_AXI_ARESETN && !aw_pending && !S_AXI_BVALID;

    assign S_AXI_WREADY =
        S_AXI_ARESETN && !w_pending && !S_AXI_BVALID;

    assign S_AXI_ARREADY =
        S_AXI_ARESETN && !S_AXI_RVALID;

    assign S_AXI_BRESP = 2'b00;
    assign S_AXI_RRESP = 2'b00;

    // Instantiate the original CORDIC core
    cordic_core cordic_inst (
        .clk         (S_AXI_ACLK),
        .reset       (~S_AXI_ARESETN),
        .start       (start_pulse),
        .x_in        (x_input),
        .y_in        (y_input),
        .angle_in    (angle_input),
        .busy        (busy),
        .done        (done),
        .x_out       (x_output),
        .y_out       (y_output),
        .angle_out   (angle_output),
        .cycle_count (cycle_count)
    );

    // AXI write logic
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            aw_pending  <= 1'b0;
            w_pending   <= 1'b0;
            awaddr_reg  <= 0;
            wdata_reg   <= 0;
            wstrb_reg   <= 0;
            S_AXI_BVALID <= 1'b0;

            x_input     <= 0;
            y_input     <= 0;
            angle_input <= 0;

            start_pulse <= 1'b0;
            done_sticky <= 1'b0;
        end
        else begin

            // START is a one-clock pulse
            start_pulse <= 1'b0;

            // Store completion until next START
            if (done)
                done_sticky <= 1'b1;

            // Capture write address
            if (S_AXI_AWVALID && S_AXI_AWREADY) begin
                awaddr_reg <= S_AXI_AWADDR;
                aw_pending <= 1'b1;
            end

            // Capture write data
            if (S_AXI_WVALID && S_AXI_WREADY) begin
                wdata_reg <= S_AXI_WDATA;
                wstrb_reg <= S_AXI_WSTRB;
                w_pending <= 1'b1;
            end

            // Execute write transaction
            if (aw_pending && w_pending &&
                !S_AXI_BVALID) begin

                case (awaddr_reg[5:2])

                    // 0x00: CONTROL
                    4'h0: begin
                        if (wstrb_reg[0] &&
                            wdata_reg[0] &&
                            !busy_status) begin

                            start_pulse <= 1'b1;
                            done_sticky <= 1'b0;
                        end
                    end

                    // 0x08: X_INPUT
                    4'h2: begin
                        for (i = 0; i < 4; i = i + 1)
                            if (wstrb_reg[i])
                                x_input[i*8 +: 8]
                                    <= wdata_reg[i*8 +: 8];
                    end

                    // 0x0C: Y_INPUT
                    4'h3: begin
                        for (i = 0; i < 4; i = i + 1)
                            if (wstrb_reg[i])
                                y_input[i*8 +: 8]
                                    <= wdata_reg[i*8 +: 8];
                    end

                    // 0x10: ANGLE_INPUT
                    4'h4: begin
                        for (i = 0; i < 4; i = i + 1)
                            if (wstrb_reg[i])
                                angle_input[i*8 +: 8]
                                    <= wdata_reg[i*8 +: 8];
                    end

                    // Ignore writes to read-only registers
                    default: begin
                    end

                endcase

                aw_pending   <= 1'b0;
                w_pending    <= 1'b0;
                S_AXI_BVALID <= 1'b1;
            end

            // Complete write response
            if (S_AXI_BVALID && S_AXI_BREADY)
                S_AXI_BVALID <= 1'b0;

        end
    end

    // AXI read logic
    always @(posedge S_AXI_ACLK) begin
        if (!S_AXI_ARESETN) begin
            S_AXI_RVALID <= 1'b0;
            S_AXI_RDATA  <= 0;
        end
        else begin

            if (S_AXI_ARVALID && S_AXI_ARREADY) begin

                case (S_AXI_ARADDR[5:2])

                    // 0x00: CONTROL
                    4'h0: S_AXI_RDATA <= 32'b0;

                    // 0x04: STATUS
                    4'h1: S_AXI_RDATA <=
                        {30'b0, done_sticky, busy_status};

                    // 0x08: X_INPUT
                    4'h2: S_AXI_RDATA <= x_input;

                    // 0x0C: Y_INPUT
                    4'h3: S_AXI_RDATA <= y_input;

                    // 0x10: ANGLE_INPUT
                    4'h4: S_AXI_RDATA <= angle_input;

                    // 0x14: X_OUTPUT
                    4'h5: S_AXI_RDATA <= x_output;

                    // 0x18: Y_OUTPUT
                    4'h6: S_AXI_RDATA <= y_output;

                    // 0x1C: ANGLE_OUTPUT
                    4'h7: S_AXI_RDATA <= angle_output;

                    // 0x20: CYCLE_COUNT
                    4'h8: S_AXI_RDATA <= cycle_count;

                    default: S_AXI_RDATA <= 32'b0;

                endcase

                S_AXI_RVALID <= 1'b1;
            end
            else if (S_AXI_RVALID && S_AXI_RREADY) begin
                S_AXI_RVALID <= 1'b0;
            end

        end
    end
    // Debug outputs for ILA
    assign dbg_start = start_pulse;
    assign dbg_busy  = busy;
    assign dbg_done  = done_sticky;
    assign dbg_x     = x_output;
    assign dbg_y     = y_output;

endmodule
