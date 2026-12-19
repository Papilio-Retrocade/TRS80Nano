`timescale 1ns/1ps
// stubs
module ELVDS_OBUF(input I, output O, output OB); assign O=I; assign OB=~I; endmodule
module osd_u8g2(input clk, input reset, input data_in_strobe, input data_in_start, input [7:0] data_in,
	input hs, input vs, input [5:0] r_in, g_in, b_in, output reg [5:0] r_out, g_out, b_out, output osd_status);
	assign osd_status = 0;
	always @(posedge clk) begin r_out<=r_in; g_out<=g_in; b_out<=b_in; end
endmodule
module hdmi #(parameter AUDIO_RATE=48000, AUDIO_BIT_WIDTH=16, VENDOR_NAME=0, PRODUCT_DESCRIPTION=0)
 (input clk_pixel_x5, input clk_pixel, input clk_audio, input reset, input sync_req, input [23:0] rgb,
  output [10:0] cx_o, output [9:0] cy_o, output hs_o, vs_o, input [31:0] audio_sample_word,
  output [2:0] tmds, output tmds_clock);
	reg [10:0] cx; reg [9:0] cy;
	always @(posedge clk_pixel) if (reset) begin cx<=0; cy<=0; end else
		if (cx==857) begin cx<=0; if (sync_req) cy<=0; else if (cy!=524) cy<=cy+1; end else cx<=cx+1;
	assign cx_o=cx; assign cy_o=cy; assign hs_o=1; assign vs_o=1; assign tmds=0; assign tmds_clock=0;
	// capture
	reg [23:0] cap [0:480*720-1]; reg [10:0] px; reg [9:0] py;
	always @(posedge clk_pixel) begin px<=cx; py<=cy; if (px<720 && py<480) cap[py*720+px] <= rgb; end
endmodule

module tb;
	reg clk_sys=0, clk_pix=0, clk5=0, rst_n=0;
	always #11.7848 clk_sys=~clk_sys;      // 42.43 MHz
	always #18.5185 clk_pix=~clk_pix;     // 27 MHz
	// source timing: 672 x 264 per line 4 sys clocks per pixel (10.6 MHz). Active 384 x 192 at (x 100.., line 40..)
	reg [1:0] div=0; reg [12:0] pad=0; wire ce = (div==2'd3) && pad==0; reg [9:0] hx=0; reg [8:0] vy=0;
	reg hb=1, vb=1; reg [5:0] r=0;
	always @(posedge clk_sys) begin
		if (pad!=0) pad<=pad-1; else div<=div+1;
		if (ce) begin
			if (hx==672) begin hx<=0; if (vy==259) begin vy<=0; pad<=7930; end else vy<=vy+1; end else hx<=hx+1;
		end
	end
	// recompute properly in combinational style
	wire act_h = (hx>=100 && hx<484), act_v = (vy>=36 && vy<228);
	wire [5:0] rr = vy[5:0];
	wire [5:0] gg = hx[5:0];
	video_out dut(.clk_sys(clk_sys),.clk_pix(clk_pix),.clk_pix5(clk5),.rst_n(rst_n),
		.ce_pix(ce),.r6(rr),.g6(gg),.b6(6'd5),.hblank(!act_h),.vblank(!act_v),
		.mcu_start(1'b0),.mcu_osd_strobe(1'b0),.mcu_data(8'h0),.osd_status(),.audio(16'h0),.scanlines(2'd0),
		.tmds_clk_n(),.tmds_clk_p(),.tmds_d_n(),.tmds_d_p());
	integer f, errs, n;
	integer last=0, cnt=0, k; reg rs_d=0;
	always @(posedge clk_pix) begin
		rs_d <= dut.sync_req && dut.eol;
		if (dut.sync_req && dut.eol) begin
			k = $time/1000 - last; last = $time/1000;
			cnt = cnt+1;
			$display("restart %0d interval %0d ns locked=%0d", cnt, k, dut.locked);
		end
	end
	reg [23:0] v; integer y, x, srow, exp_r;
	initial begin
		#200 rst_n=1;
		#(16900000*12);
		errs=0; n=0;
		// output geometry: 192 lines*2 = 384, top margin (480-384)/2 = 48; width 384 -> left margin 168
		for (y=0;y<480;y=y+1) for (x=0;x<720;x=x+1) begin
			v = dut.hdmi_i.cap[y*720+x];
			if (y>=48 && y<48+384 && x>=168 && x<168+384) begin
				srow = (y-48)/2;
				if (v[23:18] !== (srow+36)%64 || v[15:10] !== (x-168+100)%64) begin errs=errs+1; if (errs<8) $display("mismatch at x=%0d y=%0d got r=%0d g=%0d want r=%0d g=%0d", x,y,v[23:18],v[15:10],(srow+36)%64,(x-168+100)%64); end
				n=n+1;
			end else if ((v[23:18]!==0 || v[15:10]!==0)) begin errs=errs+1; if (errs<8) $display("non-black outside at x=%0d y=%0d (%h)",x,y,v); end
		end
		$display("checked %0d pixels, errors=%0d, rH=%0d rW=%0d", n, errs, dut.rH, dut.rW);
		$finish;
	end
endmodule
