`timescale 1ns / 1ps

module tb_cordic_axi;

    reg clk = 0;
    always #5.556 clk = ~clk;

    reg resetn = 0;

    reg [5:0] awaddr = 0;
    reg awvalid = 0;
    wire awready;

    reg [31:0] wdata = 0;
    reg [3:0] wstrb = 4'b1111;
    reg wvalid = 0;
    wire wready;

    wire [1:0] bresp;
    wire bvalid;
    reg bready = 0;

    reg [5:0] araddr = 0;
    reg arvalid = 0;
    wire arready;

    wire [31:0] rdata;
    wire [1:0] rresp;
    wire rvalid;
    reg rready = 0;

    wire dbg_start, dbg_busy, dbg_done;
    wire [31:0] dbg_x, dbg_y;

    integer passed = 0;
    integer failed = 0;

    cordic_axi DUT (
        .s00_axi_aclk(clk),
        .s00_axi_aresetn(resetn),

         .s00_axi_awaddr(awaddr),
         .s00_axi_awprot(3'b000),
         .s00_axi_awvalid(awvalid),
         .s00_axi_awready(awready),

         .s00_axi_wdata(wdata),
         .s00_axi_wstrb(wstrb),
         .s00_axi_wvalid(wvalid),
         .s00_axi_wready(wready),

         .s00_axi_bresp(bresp),
         .s00_axi_bvalid(bvalid),
         .s00_axi_bready(bready),

         .s00_axi_araddr(araddr),
         .s00_axi_arprot(3'b000),
         .s00_axi_arvalid(arvalid),
         .s00_axi_arready(arready),

         .s00_axi_rdata(rdata),
         .s00_axi_rresp(rresp),
         .s00_axi_rvalid(rvalid),
         .s00_axi_rready(rready),

         .dbg_start(dbg_start),
         .dbg_busy(dbg_busy),
         .dbg_done(dbg_done),
         .dbg_x(dbg_x),
         .dbg_y(dbg_y)
    );

// AXI write transaction
task axi_write;
    input [5:0] addr;
    input [31:0] data;
    begin
        @(negedge clk);
        awaddr = addr;
        awvalid = 1;
        wdata = data;
        wvalid = 1;
        bready = 1;

          fork
              begin
                  @(posedge clk);
                  while (!awready)
                      @(posedge clk);
                  @(negedge clk);
                  awvalid = 0;
              end

              begin
                  @(posedge clk);
                  while (!wready)
                      @(posedge clk);
                  @(negedge clk);
                  wvalid = 0;
              end
          join

          @(posedge clk);
          while (!bvalid)
              @(posedge clk);

          if (bresp !== 2'b00) begin
              $display("ERROR: AXI write response");
              $finish;
          end

          @(negedge clk);
          bready = 0;
    end
endtask

// AXI read transaction
task axi_read;
    input [5:0] addr;
    output [31:0] data;
    begin
        @(negedge clk);
        araddr = addr;
        arvalid = 1;
        rready = 1;

          @(posedge clk);
          while (!arready)
              @(posedge clk);

          @(negedge clk);
          arvalid = 0;

          @(posedge clk);
          while (!rvalid)
              @(posedge clk);

          data = rdata;

          if (rresp !== 2'b00) begin
              $display("ERROR: AXI read response");
              $finish;
          end

          @(negedge clk);
          rready = 0;
    end
endtask

// Execute and verify one CORDIC operation

task run_test;
    input integer test_id;
    input signed [31:0] x, y, angle;
    input signed [31:0] expected_x;
    input signed [31:0] expected_y;
    input signed [31:0] expected_angle;

    reg [31:0] status;
    reg signed [31:0] actual_x;
    reg signed [31:0] actual_y;
    reg signed [31:0] actual_angle;
    reg [31:0] cycles;
    integer polls;

    begin
        axi_write(6'h08, x);
        axi_write(6'h0C, y);
        axi_write(6'h10, angle);

          // Start computation
          axi_write(6'h00, 32'd1);

          // Poll DONE flag
          status = 0;
          polls = 0;

          while ((status[1] !== 1'b1) &&
                 (polls < 100)) begin
              axi_read(6'h04, status);
              polls = polls + 1;
          end

          if (status[1] !== 1'b1) begin
              $display("ERROR: DONE timeout");
              $finish;
          end

          // Read results
          axi_read(6'h14, actual_x);
          axi_read(6'h18, actual_y);
          axi_read(6'h1C, actual_angle);
          axi_read(6'h20, cycles);

          $display("-----------------------------");
          $display("TEST %0d", test_id);
          $display("X = %0d", actual_x);
          $display("Y = %0d", actual_y);
          $display("Residual = %0d", actual_angle);
          $display("Cycle count = %0d", cycles);

          if ((actual_x === expected_x) &&
              (actual_y === expected_y) &&
              (actual_angle === expected_angle) &&
              (cycles === 32'd22)) begin

              $display("BIT-EXACT CHECK: PASS");
              passed = passed + 1;

          end else begin
              $display("BIT-EXACT CHECK: FAIL");
              failed = failed + 1;
          end
    end
endtask

initial begin
    repeat (5) @(negedge clk);
    resetn = 1;
    repeat (3) @(negedge clk);

    $display("CORDIC AXI4-LITE VERIFICATION");

    // Test 1: Zero-degree rotation
    run_test(1,
        32'sd268435456, 32'sd0, 32'sd0,
        32'sd268435458, 32'sd114, -32'sd113);

    // Test 2: Positive 45-degree rotation
    run_test(2,

              32'sd268435456, 32'sd0, 32'sd210828714,
              32'sd189812219, 32'sd189812843, -32'sd439);

          // Test 3: Negative 45-degree rotation
          run_test(3,
              32'sd134217728, 32'sd134217728,
              -32'sd210828714,
              32'sd189812530, 32'sd312, -32'sd439);

          $display("=============================");
          $display("TOTAL PASSED: %0d / 3", passed);
          $display("TOTAL FAILED: %0d", failed);
          $display("=============================");

          #100;
          $finish;
    end

    // Simulation watchdog
    initial begin
        #100000;
        $display("ERROR: Simulation timeout");
        $finish;
    end

endmodule
