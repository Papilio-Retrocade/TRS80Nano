`timescale 1ns/1ps
// keyboard.sv check: iverilog -g2012 retro/sim/tb_keyboard.v rtl/keyboard.sv
module tb;
	reg clk = 0; always #10 clk = ~clk;
	reg [10:0] ps2 = 0; reg [7:0] a = 0; reg lay = 0; reg rst = 1;
	wire [7:0] d;
	keyboard dut(.reset(rst), .clk_sys(clk), .ps2_key(ps2), .addr(a), .key_data(d), .kblayout(lay));
	integer err = 0;
	task ev(input p, input e, input [7:0] c); begin
		@(posedge clk); ps2 <= {~ps2[10], p, e, c}; repeat (3) @(posedge clk); end endtask
	task chk(input [7:0] ad, input [7:0] want, input [8*24-1:0] what); begin
		a = ad; #1; if (d !== want) begin err = err + 1; $display("FAIL %0s: addr %h got %h want %h", what, ad, d, want); end
		else $display("ok   %0s", what); end endtask
	initial begin
		repeat (4) @(posedge clk); rst <= 0; repeat (4) @(posedge clk);
		// TRS-80 layout
		ev(1,0,8'h1C); chk(8'h01, 8'h02, "A down"); chk(8'h80, 8'h00, "no shift");
		ev(0,0,8'h1C); chk(8'h01, 8'h00, "A up");
		ev(1,0,8'h12); ev(1,0,8'h1E); chk(8'h10, 8'h04, "shift+2 pos: 2"); chk(8'h80, 8'h01, "shift+2 pos: shift");
		ev(0,0,8'h1E); ev(0,0,8'h12); chk(8'hFF, 8'h00, "all up");
		ev(1,0,8'h4E); chk(8'h20, 8'h04, "- is : in TRS layout"); ev(0,0,8'h4E);
		ev(1,0,8'h54); chk(8'h01, 8'h01, "[ is @ in TRS layout"); ev(0,0,8'h54);
		ev(1,0,8'h76); chk(8'h40, 8'h04, "Esc = BREAK"); ev(0,0,8'h76);
		ev(1,0,8'h14); chk(8'h40, 8'h10, "Ctrl = DOWN"); chk(8'h80, 8'h01, "Ctrl = SHIFT"); ev(0,0,8'h14);
		chk(8'h80, 8'h00, "Ctrl up, no shift");
		ev(1,1,8'h6C); chk(8'h40, 8'h02, "E0 Home = CLEAR"); ev(0,1,8'h6C);
		ev(1,0,8'h1C); ev(1,0,8'h45); chk(8'h11, 8'h03, "rows ORed (A and 0)"); ev(0,0,8'h1C); ev(0,0,8'h45);
		// PC layout
		lay = 1; repeat (3) @(posedge clk);
		ev(1,0,8'h12); ev(1,0,8'h1E); chk(8'h01, 8'h01, "pc shift+2 = @"); chk(8'h80, 8'h00, "pc @ no shift");
		ev(0,0,8'h12); chk(8'h80, 8'h00, "shift up first"); ev(0,0,8'h1E); chk(8'hFF, 8'h00, "@ released");
		ev(1,0,8'h55); chk(8'h20, 8'h20, "pc = is -"); chk(8'h80, 8'h01, "pc = with shift"); ev(0,0,8'h55);
		ev(1,0,8'h12); ev(1,0,8'h4C); chk(8'h20, 8'h04, "pc shift+; = :"); chk(8'h80, 8'h00, "pc : no shift");
		ev(0,0,8'h4C); chk(8'h80, 8'h01, "shift held again"); ev(0,0,8'h12);
		ev(1,0,8'h52); chk(8'h10, 8'h80, "pc ' = 7"); chk(8'h80, 8'h01, "pc ' with shift"); ev(0,0,8'h52);
		ev(1,0,8'h12); ev(1,0,8'h3E); chk(8'h20, 8'h04, "pc shift+8 = :"); chk(8'h80, 8'h01, "pc * with shift");
		ev(0,0,8'h3E); ev(0,0,8'h12);
		ev(1,0,8'h1C); ev(1,0,8'h12); chk(8'h80, 8'h01, "letter keeps shift"); ev(0,0,8'h12); ev(0,0,8'h1C);
		chk(8'hFF, 8'h00, "all up at end");
		$display("keyboard: %0d failures", err); $finish;
	end
endmodule
