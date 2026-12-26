//  Group  : T15
//  Team project (student identifiers removed for portfolio edition).
module cordic_core
   (
    input  wire clk, reset, start,
    input  wire signed [31:0] x_in, y_in, angle_in,
    output wire busy, done,
    output wire signed [31:0] x_out, y_out, angle_out,
    output wire [31:0] cycle_count
   );

   wire [2:0] x_sel, y_sel;                         // control signals
   wire [1:0] step_sel, z_sel, cc_sel;
   wire       z_bigger_zero, step_less_20;          // status signals

   cordic_controller ctrl
      (.clk(clk), .reset(reset), .start(start),
       .z_bigger_zero(z_bigger_zero), .step_less_20(step_less_20),
       .step_sel(step_sel), .x_sel(x_sel), .y_sel(y_sel), .z_sel(z_sel), .cc_sel(cc_sel),
       .busy(busy), .done_tick(done));

   cordic_datapath dpath
      (.clk(clk), .reset(reset),
       .x_in(x_in), .y_in(y_in), .angle_in(angle_in),
       .step_sel(step_sel), .x_sel(x_sel), .y_sel(y_sel), .z_sel(z_sel), .cc_sel(cc_sel),
       .z_bigger_zero(z_bigger_zero), .step_less_20(step_less_20),
       .x_out(x_out), .y_out(y_out), .angle_out(angle_out), .cycle_count(cycle_count));

endmodule

// Controller
module cordic_controller
   (
    input  wire clk, reset,
    input  wire start,
    input  wire z_bigger_zero, step_less_20,          // status
    output reg  [2:0] x_sel, y_sel,                   // control
    output reg  [1:0] step_sel, z_sel, cc_sel,
    output reg  done_tick, busy
   );

   localparam [1:0] idle = 2'b00,
                    op   = 2'b01,
                    done = 2'b10;

   // x/y select codes: 000 load, 001 rotate (Z>0), 010 hold, 011 rotate (Z<=0), 100 gain correction
   // z/step/cc codes:  00 load,  01 update (Z>0 / +1), 10 hold, 11 update (Z<=0)

   reg [1:0] state_reg, state_next;

   // Output logic: Mealy outputs depend on state and input
   always @*
   begin
      // defaults: hold everything
      busy = 1'b0;  done_tick = 1'b0;
      x_sel = 3'b010;  y_sel = 3'b010;
      z_sel = 2'b10;  cc_sel = 2'b10;  step_sel = 2'b10;
      case (state_reg)
         idle, done:                                  // busy is low: a start is accepted
            begin
               done_tick = (state_reg == done);
               if (start)
                  begin
                     x_sel = 3'b000;  y_sel = 3'b000;
                     z_sel = 2'b00;  cc_sel = 2'b00;  step_sel = 2'b00;
                  end
            end
         op:
            begin
               busy   = 1'b1;
               cc_sel = 2'b01;                         // cc <- cc + 1
               if (step_less_20)
                  begin                                // one CORDIC iteration
                     x_sel    = z_bigger_zero ? 3'b001 : 3'b011;
                     y_sel    = z_bigger_zero ? 3'b001 : 3'b011;
                     z_sel    = z_bigger_zero ? 2'b01  : 2'b11;
                     step_sel = 2'b01;                 // step <- step + 1
                  end
               else
                  begin                                // last op cycle: gain correction
                     x_sel = 3'b100;
                     y_sel = 3'b100;
                  end
            end
         default: ;
      endcase
   end

   // State transition logic (combinational)
   always @*
   begin
      case (state_reg)
         idle:    state_next = start ? op : idle;
         op:      state_next = step_less_20 ? op : done;
         done:    state_next = start ? op : idle;
         default: state_next = idle;
      endcase
   end

   // State transition (synchronous reset)
   always @(posedge clk)
      if (reset)
         state_reg <= idle;
      else
         state_reg <= state_next;

endmodule

// Data path
module cordic_datapath
   (
    input  wire clk, reset,
    input  wire signed [31:0] x_in, y_in, angle_in,
    input  wire [2:0] x_sel, y_sel,                             // control
    input  wire [1:0] step_sel, z_sel, cc_sel,
    output wire z_bigger_zero, step_less_20,                    // status
    output wire signed [31:0] x_out, y_out, angle_out,
    output wire [31:0] cycle_count
   );

   localparam signed [31:0] PI      = 32'sd843314856;   // pi   in <32,28>
   localparam signed [31:0] HALF_PI = 32'sd421657428;   // pi/2 in <32,28>

   reg signed [31:0] x_reg, x_next, y_reg, y_next, z_reg, z_next;
   reg        [31:0] cc_reg, cc_next;
   reg        [4:0]  step_reg, step_next;
   reg signed [31:0] angle;
   wire signed [31:0] x_sh, y_sh;
   reg  signed [31:0] x_ld, y_ld, z_ld;
   wire signed [31:0] x_k, y_k;

   // data registers (synchronous reset)
   always @(posedge clk)
      if (reset)
         begin
            x_reg <= 0;  y_reg <= 0;  z_reg <= 0;  step_reg <= 0;  cc_reg <= 0;
         end
      else
         begin
            x_reg <= x_next;  y_reg <= y_next;  z_reg <= z_next;
            step_reg <= step_next;  cc_reg <= cc_next;
         end

   // angles ROM: angles[step]
   always @*
      case (step_reg)
         5'd0:    angle = 32'sd210828714;
         5'd1:    angle = 32'sd124459457;
         5'd2:    angle = 32'sd65760959;
         5'd3:    angle = 32'sd33381289;
         5'd4:    angle = 32'sd16755421;
         5'd5:    angle = 32'sd8385878;
         5'd6:    angle = 32'sd4193962;
         5'd7:    angle = 32'sd2097109;
         5'd8:    angle = 32'sd1048570;
         5'd9:    angle = 32'sd524287;
         5'd10:   angle = 32'sd262143;
         5'd11:   angle = 32'sd131071;
         5'd12:   angle = 32'sd65535;
         5'd13:   angle = 32'sd32767;
         5'd14:   angle = 32'sd16383;
         5'd15:   angle = 32'sd8191;
         5'd16:   angle = 32'sd4095;
         5'd17:   angle = 32'sd2047;
         5'd18:   angle = 32'sd1024;
         5'd19:   angle = 32'sd511;
         default: angle = 32'sd0;
      endcase

   // quadrant pre-rotation on load: an angle outside [-pi/2, pi/2] is brought
   // back by +/- pi, which is the same as negating x and y
   always @*
      if (angle_in > HALF_PI)
         begin  x_ld = -x_in;  y_ld = -y_in;  z_ld = angle_in - PI;  end
      else if (angle_in < -HALF_PI)
         begin  x_ld = -x_in;  y_ld = -y_in;  z_ld = angle_in + PI;  end
      else
         begin  x_ld =  x_in;  y_ld =  y_in;  z_ld = angle_in;       end

   // gain correction: v * K, K = 0.60725293 = 163008218 / 2^28, done with shifts and adds
   function signed [31:0] mul_k;
      input signed [31:0] v;
      reg   signed [63:0] w, s;
      begin
         w = {{32{v[31]}}, v};
         s = (w <<< 27) + (w <<< 24) + (w <<< 23) + (w <<< 21) + (w <<< 20) + (w <<< 18)
           + (w <<< 17) + (w <<< 16) + (w <<< 14) + (w <<< 11) + (w <<< 10) + (w <<< 9)
           + (w <<< 7)  + (w <<< 6)  + (w <<< 4)  + (w <<< 3)  + (w <<< 1)
           + 64'sd134217728;                     // + 0.5 LSB for rounding
         mul_k = s >>> 28;
      end
   endfunction

   // function units and status signals
   assign x_sh = x_reg >>> step_reg;        // arithmetic shift
   assign y_sh = y_reg >>> step_reg;
   assign x_k  = mul_k(x_reg);
   assign y_k  = mul_k(y_reg);
   assign z_bigger_zero = (z_reg > 0);
   assign step_less_20  = (step_reg < 5'd20);

   // input multiplexers
   always @*
      case (x_sel)
         3'b000:  x_next = x_ld;
         3'b001:  x_next = x_reg - y_sh;
         3'b011:  x_next = x_reg + y_sh;
         3'b100:  x_next = x_k;
         default: x_next = x_reg;           // 010: hold
      endcase
   always @*
      case (y_sel)
         3'b000:  y_next = y_ld;
         3'b001:  y_next = y_reg + x_sh;
         3'b011:  y_next = y_reg - x_sh;
         3'b100:  y_next = y_k;
         default: y_next = y_reg;           // 010: hold
      endcase
   always @*
      case (z_sel)
         2'b00:   z_next = z_ld;
         2'b01:   z_next = z_reg - angle;
         2'b11:   z_next = z_reg + angle;
         default: z_next = z_reg;           // 10: hold
      endcase
   always @*
      case (step_sel)
         2'b00:   step_next = 5'd0;
         2'b01:   step_next = step_reg + 5'd1;
         default: step_next = step_reg;     // 10: hold
      endcase
   always @*
      case (cc_sel)
         2'b00:   cc_next = 32'd1;
         2'b01:   cc_next = cc_reg + 32'd1;
         default: cc_next = cc_reg;         // 10: hold
      endcase

   // data outputs
   assign x_out       = x_reg;
   assign y_out       = y_reg;
   assign angle_out   = z_reg;
   assign cycle_count = cc_reg;

endmodule
