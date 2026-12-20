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
