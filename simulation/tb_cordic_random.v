`timescale 1ns / 1ps
module tb_cordic_random;
    reg clk = 0;
    always #5.556 clk = ~clk;
    reg resetn = 0;
    reg [5:0] awaddr = 0, araddr = 0;
    reg awvalid = 0, wvalid = 0, bready = 0;
    reg arvalid = 0, rready = 0;
    reg [31:0] wdata = 0;
    wire [31:0] rdata;
    wire awready, wready, bvalid, arready, rvalid;
    wire [1:0] bresp, rresp;
    wire dbg_start, dbg_busy, dbg_done;
    wire [31:0] dbg_x, dbg_y;
    integer passed = 0, failed = 0, completed = 0;
    integer region_hits [0:3];
    integer sign_hits [0:3];
    integer cross_hits [0:15];
    integer covered_regions = 0, covered_signs = 0, covered_cross = 0;
    integer j;
    real max_x_error = 0.0, max_y_error = 0.0, max_residual = 0.0;
    localparam real Q = 268435456.0;

    cordic_axi DUT (
        .s00_axi_aclk(clk), .s00_axi_aresetn(resetn),
        .s00_axi_awaddr(awaddr), .s00_axi_awprot(3'b000),
        .s00_axi_awvalid(awvalid), .s00_axi_awready(awready),
        .s00_axi_wdata(wdata), .s00_axi_wstrb(4'b1111),
        .s00_axi_wvalid(wvalid), .s00_axi_wready(wready),
        .s00_axi_bresp(bresp), .s00_axi_bvalid(bvalid), .s00_axi_bready(bready),
        .s00_axi_araddr(araddr), .s00_axi_arprot(3'b000),
        .s00_axi_arvalid(arvalid), .s00_axi_arready(arready),
        .s00_axi_rdata(rdata), .s00_axi_rresp(rresp),
        .s00_axi_rvalid(rvalid), .s00_axi_rready(rready),
        .dbg_start(dbg_start), .dbg_busy(dbg_busy), .dbg_done(dbg_done),
        .dbg_x(dbg_x), .dbg_y(dbg_y)
    );

    task axi_write;
        input [5:0] addr;
        input [31:0] data;
        begin
            @(negedge clk);
            awaddr = addr; awvalid = 1;
            wdata = data; wvalid = 1; bready = 0;
            fork
                 begin
                     @(posedge clk); while (!awready) @(posedge clk);
                     @(negedge clk); awvalid = 0;

                  end
                  begin
                      @(posedge clk); while (!wready) @(posedge clk);
                      @(negedge clk); wvalid = 0;
                  end
              join
              bready = 1;
              @(posedge clk); while (!bvalid) @(posedge clk);
              if (bresp !== 2'b00) begin
                   $display("ERROR: AXI write response"); $finish;
              end
              @(negedge clk); bready = 0;
        end
    endtask

    task axi_read;
        input [5:0] addr;
        output [31:0] data;
        begin
            @(negedge clk); araddr = addr; arvalid = 1; rready = 0;
            @(posedge clk); while (!arready) @(posedge clk);
            @(negedge clk); arvalid = 0; rready = 1;
            @(posedge clk); while (!rvalid) @(posedge clk);
            data = rdata;
            if (rresp !== 2'b00) begin
                $display("ERROR: AXI read response"); $finish;
            end
            @(negedge clk); rready = 0;
        end
    endtask

    function real abs_real;
        input real v;
        begin abs_real = (v < 0.0) ? -v : v; end
    endfunction

    task run_test;
        input integer id;
        input signed [31:0] x, y, angle, ex, ey, ez;
        reg [31:0] status, cycles;
        reg signed [31:0] ax, ay, az;
        integer polls, region, signs;
        real xr, yr, theta, ideal_x, ideal_y, dx, dy, dz;
        begin
            axi_write(6'h08, x);
            axi_write(6'h0C, y);
            axi_write(6'h10, angle);
            axi_write(6'h00, 32'd1);
            status = 0; polls = 0;
            while ((status[1] !== 1'b1) && (polls < 100)) begin
                axi_read(6'h04, status); polls = polls + 1;
            end
            if (status[1] !== 1'b1) begin
                $display("ERROR: test %0d DONE timeout", id); $finish;
            end
            axi_read(6'h14, ax); axi_read(6'h18, ay);
            axi_read(6'h1C, az); axi_read(6'h20, cycles);
            completed = completed + 1;
            if ((ax === ex) && (ay === ey) && (az === ez) && (cycles === 32'd22)) begin
                passed = passed + 1;
                $display("RANDOM TEST %0d: PASS", id);
            end else begin
                failed = failed + 1;
                $display("RANDOM TEST %0d: FAIL input=%0d,%0d,%0d", id,x,y,angle);
                $display("actual=%0d,%0d,%0d expected=%0d,%0d,%0d cycles=%0d",
ax,ay,az,ex,ey,ez,cycles);
            end
            // Functional coverage of completed test inputs (not RTL code coverage).
            if (angle < -32'sd421657428) region = 0;
            else if (angle < 0) region = 1;
            else if (angle <= 32'sd421657428) region = 2;
            else region = 3;
            signs = (x < 0 ? 2 : 0) + (y < 0 ? 1 : 0);
            region_hits[region] = region_hits[region] + 1;
            sign_hits[signs] = sign_hits[signs] + 1;
            cross_hits[4*region+signs] = cross_hits[4*region+signs] + 1;
            // Numerical errors against ideal rotation of quantized inputs.
            // Trigonometric system functions are used only in the testbench.
            if ((^ax !== 1'bx) && (^ay !== 1'bx) && (^az !== 1'bx)) begin

                  xr = $itor(x)/Q; yr = $itor(y)/Q; theta = $itor(angle)/Q;
                  ideal_x = xr*$cos(theta) - yr*$sin(theta);
                  ideal_y = xr*$sin(theta) + yr*$cos(theta);
                  dx = abs_real($itor(ax)/Q - ideal_x);
                  dy = abs_real($itor(ay)/Q - ideal_y);
                  dz = abs_real($itor(az)/Q);
                  if (dx > max_x_error) max_x_error = dx;
                  if (dy > max_y_error) max_y_error = dy;
                  if (dz > max_residual) max_residual = dz;
              end else $display("ERROR: unknown output; numerical error unavailable for test %0d",id);
        end
    endtask

    initial begin
         for (j=0;j<4;j=j+1) begin region_hits[j]=0; sign_hits[j]=0; end
         for (j=0;j<16;j=j+1) cross_hits[j]=0;
         repeat (5) @(negedge clk); resetn=1;
         repeat (3) @(negedge clk);
         $display("CORDIC RANDOM VERIFICATION: 100 vectors, seed 302");
         // Seeded random vectors generated offline; expected values from
         // the project's extended C reference in cordic_demo_final.c.
         run_test(1, 32'sd168622195, 32'sd241430748, -32'sd437411964, 32'sd231124026, -32'sd182493653,
32'sd345);
         run_test(2, -32'sd228126709, 32'sd137523020, 32'sd10772531, -32'sd233460544, 32'sd128259698, -32'sd164);
         run_test(3, -32'sd55963247, 32'sd155700701, -32'sd114110185, 32'sd13229280, 32'sd164922950, -32'sd164);
         run_test(4, -32'sd147306434, -32'sd237633367, 32'sd529446158, 32'sd276304899, -32'sd42713053,
32'sd275);
         run_test(5, -32'sd32505565, -32'sd131379186, 32'sd232154639, 32'sd78890647, -32'sd109969847, -32'sd500);
         run_test(6, -32'sd210689009, -32'sd186910601, -32'sd59801128, -32'sd246778065, -32'sd135742469, -32'sd161);
         run_test(7, 32'sd136586223, 32'sd240512501, -32'sd220496644, 32'sd269122267, 32'sd63837806,
32'sd1);
         run_test(8, 32'sd202785871, 32'sd137151863, 32'sd800287924, -32'sd222076247, -32'sd103028555,
32'sd137);
         run_test(9, 32'sd42437118, -32'sd118720609, -32'sd653510405, -32'sd109385959, 32'sd62691338,
32'sd150);
         run_test(10, -32'sd202120993, 32'sd54700581, -32'sd422643253, 32'sd55442624, 32'sd201918708,
32'sd172);
         run_test(11, 32'sd177354375, 32'sd42746437, 32'sd802600931, -32'sd181776910, -32'sd15459171,
32'sd4);
         run_test(12, -32'sd9437765, 32'sd37080991, 32'sd330176367, -32'sd38102892, 32'sd3498702, -32'sd490);
         run_test(13, 32'sd196903469, -32'sd1459566, -32'sd549618334, -32'sd91644123, -32'sd174282703,
-32'sd489);
         run_test(14, -32'sd241492230, -32'sd2106242, -32'sd805500827, 32'sd238804404, 32'sd35991513,
32'sd56);
         run_test(15, -32'sd255962700, 32'sd239658435, 32'sd20059174, -32'sd273140082, 32'sd219880794,
32'sd505);
         run_test(16, -32'sd174177682, 32'sd244195307, -32'sd492118949, 32'sd281027339, 32'sd104846774,
-32'sd384);
         run_test(17, 32'sd41444874, -32'sd204455930, 32'sd212360135, 32'sd174533087, -32'sd114272067,
-32'sd484);
         run_test(18, -32'sd28701269, -32'sd126419592, 32'sd820801818, 32'sd39190305, 32'sd123571015, -32'sd363);
         run_test(19, -32'sd52955572, 32'sd11628172, -32'sd578913938, 32'sd38967669, 32'sd37696522, -32'sd493);
         run_test(20, -32'sd62962055, -32'sd116467101, 32'sd196236311, 32'sd30884287, -32'sd128743803,
-32'sd142);
         run_test(21, -32'sd94914788, 32'sd2683145, -32'sd756212552, 32'sd90817233, 32'sd27717253,
32'sd271);
         run_test(22, -32'sd205784856, 32'sd236170445, -32'sd756549694, 32'sd270142464, -32'sd158577848, 32'sd27);
         run_test(23, 32'sd118834136, 32'sd172273896, -32'sd201092127, 32'sd204338762, 32'sd45227396,
32'sd54);
         run_test(24, -32'sd105657194, 32'sd78805784, 32'sd498173307, -32'sd45915391, -32'sd123553919,
32'sd494);
         run_test(25, 32'sd25160692, 32'sd157221868, 32'sd179115593, -32'sd77529895, 32'sd139071533,
32'sd166);
         run_test(26, -32'sd198928293, -32'sd105900394, -32'sd255798559, -32'sd201560418,
32'sd100800577, -32'sd110);
         run_test(27, 32'sd139218660, 32'sd67019445, 32'sd162113224, 32'sd76534661, 32'sd134223272, -32'sd49);
         run_test(28, -32'sd123526433, 32'sd221044535, 32'sd588802681, -32'sd107519808, -32'sd229257401, 32'sd142);
         run_test(29, -32'sd42265732, 32'sd210279081, 32'sd835908190, 32'sd36448185, -32'sd211365120,
32'sd233);

        run_test(30, 32'sd121398551, -32'sd12328001, -32'sd60721264, 32'sd115540922, -32'sd39241349,
32'sd275);
        run_test(31, -32'sd131087558, 32'sd238970024, 32'sd669281698, -32'sd39812608, -32'sd269639715,
-32'sd263);
        run_test(32, -32'sd205371506, 32'sd138244920, -32'sd319554827, 32'sd52119403, 32'sd242017935,
32'sd328);
        run_test(33, 32'sd115940805, 32'sd243148445, -32'sd349470493, 32'sd265213546, -32'sd47172132,
-32'sd90);
        run_test(34, 32'sd23255342, 32'sd134308536, -32'sd709303223, 32'sd43883154, -32'sd129049846,
32'sd496);
        run_test(35, 32'sd233960741, -32'sd144823072, 32'sd633997173, -32'sd64536917, 32'sd267481471,
-32'sd396);
        run_test(36, 32'sd186080217, -32'sd136610620, -32'sd636612791, -32'sd228687653, -32'sd31468489, 32'sd62);
        run_test(37, -32'sd264880209, -32'sd208138884, 32'sd485173254, 32'sd264430637, -32'sd208709743, 32'sd381);
        run_test(38, 32'sd193191689, 32'sd66643669, 32'sd332433158, 32'sd42743, 32'sd204363413,
32'sd503);
        run_test(39, -32'sd135144150, -32'sd253921110, -32'sd342590463, -32'sd282218955,
32'sd55608736, -32'sd212);
        run_test(40, 32'sd193153066, 32'sd232550432, 32'sd361915270, -32'sd184180924, 32'sd239718993,
32'sd449);
        run_test(41, -32'sd55691095, 32'sd110146191, 32'sd236736579, -32'sd120429551, 32'sd27026006, -32'sd464);
        run_test(42, -32'sd122928506, 32'sd76911102, 32'sd640299633, 32'sd36637732, -32'sd140301145,
32'sd464);
        run_test(43, 32'sd224308517, 32'sd260541297, -32'sd631576195, 32'sd26782957, -32'sd342751732,
-32'sd388);
        run_test(44, -32'sd70503121, 32'sd35565220, 32'sd203300596, -32'sd75664911, -32'sd22591945,
32'sd237);
        run_test(45, 32'sd43514876, 32'sd67190778, 32'sd732380375, -32'sd66835416, -32'sd44058736,
32'sd132);
        run_test(46, -32'sd216603136, 32'sd121595757, -32'sd702747132, 32'sd248381521, 32'sd3011069, -32'sd439);
        run_test(47, -32'sd267999271, 32'sd153721882, 32'sd678839740, 32'sd130842160, -32'sd279882749,
32'sd509);
        run_test(48, -32'sd267393533, 32'sd54570002, -32'sd75517939, -32'sd241731476, 32'sd126661279,
32'sd68);
        run_test(49, 32'sd224908775, -32'sd255191940, 32'sd667213696, -32'sd22561776, 32'sd339408086,
32'sd203);
        run_test(50, -32'sd74719379, 32'sd41996256, 32'sd22003454, -32'sd77907091, 32'sd35737331, -32'sd295);
        run_test(51, -32'sd82026402, 32'sd195293139, 32'sd716272996, -32'sd16003416, -32'sd211214655,
-32'sd413);
        run_test(52, -32'sd187225137, -32'sd70030625, 32'sd732724475, 32'sd199601923, -32'sd10798752,
32'sd168);
        run_test(53, 32'sd247509597, 32'sd133651933, 32'sd18784832, 32'sd237558628, 32'sd150631129,
32'sd17);
        run_test(54, -32'sd85559726, 32'sd153849255, 32'sd186331054, -32'sd164182534, 32'sd63515005,
32'sd77);
        run_test(55, 32'sd11718316, -32'sd47764528, -32'sd328495486, -32'sd40930975, -32'sd27265810, -32'sd27);
        run_test(56, 32'sd192461936, 32'sd109015072, -32'sd550636031, 32'sd7714464, -32'sd221057391, -32'sd330);
        run_test(57, 32'sd64010646, 32'sd102483450, 32'sd785186480, -32'sd84535122, -32'sd86336742,
32'sd471);
        run_test(58, -32'sd140962942, 32'sd93138228, -32'sd20852387, -32'sd133309880, 32'sd103796705,
32'sd384);
        run_test(59, 32'sd152302886, 32'sd31928437, 32'sd130621701, 32'sd119693886, 32'sd99443288, -32'sd76);
        run_test(60, -32'sd195278541, 32'sd34793738, -32'sd119800110, -32'sd161134273, 32'sd115672196,
-32'sd285);
        run_test(61, -32'sd32637007, -32'sd163198182, 32'sd623623567, 32'sd141448562, 32'sd87699061,
32'sd494);
        run_test(62, -32'sd17189845, 32'sd4252597, -32'sd292224132, -32'sd4203309, 32'sd17201965,
32'sd377);
        run_test(63, -32'sd182971665, -32'sd223118198, 32'sd632926006, 32'sd287101940, 32'sd28858865,
-32'sd465);
        run_test(64, 32'sd124063680, -32'sd141877615, -32'sd609460115, -32'sd188436658, -32'sd3560929,
-32'sd236);
        run_test(65, 32'sd168892791, -32'sd63749401, 32'sd75564352, 32'sd179954503, -32'sd14322645,
32'sd263);
        run_test(66, -32'sd32956854, 32'sd178958461, -32'sd460783473, 32'sd181847513, 32'sd6615630, -32'sd334);
        run_test(67, -32'sd201606932, 32'sd109579408, 32'sd643058072, 32'sd73686764, -32'sd217309139,
-32'sd185);
        run_test(68, -32'sd122758770, -32'sd167853167, 32'sd240002850, 32'sd53987753, -32'sd200822617,
32'sd285);

         run_test(69, -32'sd163933832, 32'sd37687564, 32'sd524397489, 32'sd26262173, -32'sd166147379, -32'sd160);
         run_test(70, -32'sd186856964, 32'sd66968698, 32'sd841870168, 32'sd186493827, -32'sd67973404,
32'sd59);
         run_test(71, -32'sd81342424, 32'sd90711655, -32'sd300878896, 32'sd46307112, 32'sd112698028, -32'sd231);
         run_test(72, -32'sd260238144, 32'sd250150256, 32'sd563536003, -32'sd84784717, -32'sd350871190,
-32'sd300);
         run_test(73, 32'sd44945023, 32'sd76451173, -32'sd540978438, 32'sd49695158, -32'sd73452221, -32'sd415);
         run_test(74, 32'sd253442422, -32'sd128863987, 32'sd671685396, -32'sd126488495, 32'sd254636306,
32'sd175);
         run_test(75, 32'sd66517065, -32'sd173306355, -32'sd689651711, -32'sd149790303, 32'sd109647060,
32'sd262);
         run_test(76, 32'sd183197728, -32'sd57430617, -32'sd157612207, 32'sd120700017, -32'sd149302339,
32'sd158);
         run_test(77, 32'sd65030780, 32'sd216270374, -32'sd78312354, 32'sd124485785, 32'sd188428146,
32'sd139);
         run_test(78, 32'sd202598970, 32'sd60095092, -32'sd774880631, -32'sd180895544, -32'sd109245433,
-32'sd426);
         run_test(79, 32'sd65915978, -32'sd25655470, 32'sd622283316, -32'sd25987519, 32'sd65785772, -32'sd367);
         run_test(80, -32'sd38295518, -32'sd7953363, 32'sd549600253, 32'sd24636272, -32'sd30378555, -32'sd184);
         run_test(81, -32'sd83624966, 32'sd205484499, -32'sd152334694, 32'sd39934722, 32'sd218225184,
32'sd65);
         run_test(82, 32'sd5231125, -32'sd81995452, -32'sd571970415, -32'sd72251364, 32'sd39119799, -32'sd104);
         run_test(83, -32'sd189808081, 32'sd7290729, -32'sd691800829, 32'sd164267348, 32'sd95375577,
32'sd0);
         run_test(84, 32'sd101732370, 32'sd29919977, 32'sd679796912, -32'sd100553480, 32'sd33670127,
32'sd253);
         run_test(85, 32'sd212130080, -32'sd65729337, -32'sd7376954, 32'sd210243816, -32'sd71533585,
32'sd241);
         run_test(86, 32'sd88549143, -32'sd68342904, 32'sd261418757, 32'sd106298266, 32'sd34819270,
32'sd236);
         run_test(87, 32'sd157906890, -32'sd203573523, 32'sd496479754, 32'sd152269666, 32'sd207823755,
-32'sd459);
         run_test(88, 32'sd35662821, 32'sd208961337, -32'sd119529727, 32'sd122187557, 32'sd173224933, -32'sd240);
         run_test(89, 32'sd183799930, 32'sd212611552, -32'sd211163405, 32'sd280330442, 32'sd20023222,
32'sd160);
         run_test(90, -32'sd68234150, -32'sd162179584, -32'sd51796662, -32'sd98067925, -32'sd146084903,
32'sd283);
         run_test(91, 32'sd121353651, 32'sd208537532, -32'sd451621597, 32'sd193721393, -32'sd143828488,
32'sd504);
         run_test(92, 32'sd178615090, 32'sd263805094, -32'sd565651766, 32'sd135468923, -32'sd288348139,
-32'sd467);
         run_test(93, -32'sd22965163, 32'sd201906104, 32'sd206196056, -32'sd156800843, 32'sd129255431,
-32'sd159);
         run_test(94, -32'sd11312364, -32'sd144124359, 32'sd317921055, 32'sd129232022, -32'sd64798809,
32'sd202);
         run_test(95, -32'sd258066121, 32'sd103191660, 32'sd413686030, -32'sd110808245, -32'sd254888553, -32'sd283);
         run_test(96, -32'sd109551284, -32'sd23731755, 32'sd196760880, -32'sd65537134, -32'sd90937144,
32'sd141);
         run_test(97, 32'sd79269983, -32'sd26447832, -32'sd6782850, 32'sd78576417, -32'sd28442302,
32'sd429);
         run_test(98, 32'sd6034868, -32'sd159484879, -32'sd756897956, -32'sd56185285, 32'sd149382265, -32'sd81);
         run_test(99, 32'sd223102288, 32'sd97793913, -32'sd45660874, 32'sd236437161, 32'sd58615264,
32'sd355);
         run_test(100, 32'sd89765767, 32'sd94527526, 32'sd692535385, -32'sd126321085, -32'sd32192070,
32'sd352);
         $display("========== RANDOM TEST SUMMARY ==========");
         $display("TOTAL COMPLETED: %0d / 100",completed);
         $display("TOTAL PASSED: %0d / 100",passed);
         $display("TOTAL FAILED: %0d",failed);
         $display("========== FUNCTIONAL COVERAGE ===========");
         for (j=0;j<4;j=j+1) begin
             $display("Angle region %0d hits: %0d",j,region_hits[j]);
             $display("Input sign bin %0d hits: %0d",j,sign_hits[j]);
             if (region_hits[j]>0) covered_regions=covered_regions+1;
             if (sign_hits[j]>0) covered_signs=covered_signs+1;
         end
         for (j=0;j<16;j=j+1) begin
             $display("Cross bin %0d hits: %0d",j,cross_hits[j]);
             if (cross_hits[j]>0) covered_cross=covered_cross+1;
         end

        $display("ANGLE REGIONS COVERED: %0d / 4",covered_regions);
        $display("INPUT SIGN BINS COVERED: %0d / 4",covered_signs);
        $display("REGION x SIGN CROSS COVERED: %0d / 16",covered_cross);
        $display("========== NUMERICAL ERROR ===============");
        $display("MAX ABS X ERROR: %0.10e",max_x_error);
        $display("MAX ABS Y ERROR: %0.10e",max_y_error);
        $display("MAX ABS RESIDUAL (rad): %0.10e",max_residual);
        $display("==========================================");
        #100; $finish;
    end
    initial begin
        #1000000;
        $display("ERROR: Simulation watchdog timeout"); $finish;
    end
endmodule
