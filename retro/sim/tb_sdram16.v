`timescale 1ns/1ps
module sdrammodel(input clk, input cs_n, ras_n, cas_n, we_n, input [1:0] ba, input [12:0] a, input [1:0] dqm, inout [15:0] dq);
	reg [15:0] mem [0:65535];
	reg [12:0] row; reg active;
	reg [15:0] q1, q2; reg [15:0] out; reg oe, oe1, oe2;
	wire [3:0] cmd = {cs_n,ras_n,cas_n,we_n};
	assign dq = oe ? out : 16'hzzzz;
	integer i; initial for (i=0;i<65536;i=i+1) mem[i]=16'hdead;
	reg [15:0] wd;
	always @(posedge clk) begin
		oe <= oe2; out <= q2; oe2 <= oe1; q2 <= q1; oe1 <= 0;
		case (cmd)
		4'b0011: begin row <= a; active <= 1; end
		4'b0101: begin q1 <= mem[{row[8:2], a[8:0]}]; oe1 <= 1; end
		4'b0100: begin
			if (!dqm[0]) mem[{row[8:2],a[8:0]}][7:0]  <= dq[7:0];
			if (!dqm[1]) mem[{row[8:2],a[8:0]}][15:8] <= dq[15:8];
		end
		default: ;
		endcase
	end
endmodule

module tb;
	reg clk=0, rst_n=0; always #11.8 clk=~clk;
	wire [12:0] sa; wire [1:0] sba, sdqm; wire [15:0] sdq; wire cs,ras,cas,we; wire ready;
	reg [16:0] aa=0, ba_=0; reg awe=0, bwe=0; reg [7:0] ad=0, bd=0; wire [7:0] ao, bo; wire astall, bstall;
	sdram16 dut(.clk(clk),.rst_n(rst_n),.ready(ready),.sd_addr(sa),.sd_ba(sba),.sd_dqm(sdqm),.sd_dq(sdq),
		.sd_cs_n(cs),.sd_ras_n(ras),.sd_cas_n(cas),.sd_we_n(we),
		.a_addr(aa),.a_we(awe),.a_din(ad),.a_dout(ao),.a_stall(astall),
		.b_addr(ba_),.b_we(bwe),.b_din(bd),.b_dout(bo),.b_stall(bstall));
	sdrammodel m(.clk(~clk),.cs_n(cs),.ras_n(ras),.cas_n(cas),.we_n(we),.ba(sba),.a(sa),.dqm(sdqm),.dq(sdq));
	integer errs=0;
	task bwr(input [16:0] ad_, input [7:0] d); begin
		@(posedge clk); ba_<=ad_; bd<=d; bwe<=1; repeat(3) @(posedge clk); while (bstall) @(posedge clk); bwe<=0; end endtask
	task awr(input [16:0] ad_, input [7:0] d); begin
		@(posedge clk); aa<=ad_; ad<=d; awe<=1; @(posedge clk); while (astall) @(posedge clk); awe<=0; end endtask
	task awp(input [16:0] ad_, input [7:0] d); begin   // one-clock pulse write
		@(posedge clk); aa<=ad_; ad<=d; awe<=1; @(posedge clk); awe<=0; @(posedge clk); while (astall) @(posedge clk); end endtask
	task brd(input [16:0] ad_, input [7:0] exp); begin
		@(posedge clk); ba_<=ad_; repeat(3) @(posedge clk); while (bstall) @(posedge clk);
		if (bo!==exp) begin errs=errs+1; $display("B read %h: got %h want %h", ad_, bo, exp); end end endtask
	task ard(input [16:0] ad_, input [7:0] exp); begin
		@(posedge clk); aa<=ad_; @(posedge clk); while (astall) @(posedge clk);
		if (ao!==exp) begin errs=errs+1; $display("A read %h: got %h want %h", ad_, ao, exp); end end endtask
	integer k;
	initial begin
		#100 rst_n=1; wait(ready);
		awr(17'h00000, 8'h11); awr(17'h00001, 8'h22); awr(17'h10000, 8'h5a); awr(17'h1ffff, 8'hc3);
		bwr(17'h04000, 8'h99); bwr(17'h04001, 8'h98);
		brd(17'h00000, 8'h11); brd(17'h00001, 8'h22); brd(17'h04000, 8'h99); brd(17'h04001, 8'h98);
		ard(17'h10000, 8'h5a); ard(17'h1ffff, 8'hc3); ard(17'h04001, 8'h98);
		// overwrite one lane, other lane intact
		bwr(17'h00000, 8'h77); brd(17'h00001, 8'h22); brd(17'h00000, 8'h77);
		// loader writes address the CPU has cached
		// (uninitialised read skipped)
		for (k=0;k<200;k=k+1) awr(17'h08000+k, k[7:0]);
		for (k=0;k<200;k=k+1) brd(17'h08000+k, k[7:0]);
		for (k=0;k<64;k=k+1) awp(17'h0a000+k, 8'h80+k[7:0]);
		for (k=0;k<64;k=k+1) brd(17'h0a000+k, 8'h80+k[7:0]);
		awp(17'h0b000, 8'h55); awp(17'h0b000, 8'h55); ard(17'h0b000, 8'h55);
		$display("errors=%0d", errs); $finish;
	end
	initial begin #20000000; $display("TIMEOUT"); $finish; end
endmodule
