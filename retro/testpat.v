//
// testpat.v - stand-alone test picture in the TRS-80's own video timing
//   673 clocks x 260 lines + 7930 clk pad at ce_pix, 384 x 192 active: colour bars, grey ramp,
//   a 1 pixel frame and a pixel-exact checker strip.  Used to check the HDMI path
//   (centering, line doubling, OSD) before any ROM exists.
//
module testpat (
	input  wire       clk,
	output wire       ce_pix,
	output reg  [5:0] r6, g6, b6,
	output reg        hblank = 1'b1, vblank = 1'b1
);
	reg [1:0] div = 2'd0;
	reg [12:0] pad = 13'd0;
	reg [9:0] hc = 10'd0;
	reg [8:0] vc = 9'd0;
	assign ce_pix = (div == 2'd3) && (pad == 13'd0);

	localparam H0 = 10'd100, W = 10'd384, V0 = 9'd36, HGT = 9'd192;

	always @(posedge clk) begin
		if (pad != 13'd0) pad <= pad - 13'd1;
		else div <= div + 2'd1;
		if (ce_pix) begin
			if (hc == 10'd672) begin
				hc <= 10'd0;
				if (vc == 9'd259) begin vc <= 9'd0; pad <= 13'd7930; end
				else vc <= vc + 9'd1;
			end else hc <= hc + 10'd1;
		end
	end

	wire act_h = (hc >= H0) && (hc < H0 + W);
	wire act_v = (vc >= V0) && (vc < V0 + HGT);
	wire [9:0] x = hc - H0;
	wire [8:0] y = vc - V0;

	always @(posedge clk) begin
		hblank <= !act_h;
		vblank <= !act_v;
		// frame
		if (x == 0 || x == W - 1 || y == 0 || y == HGT - 1) begin r6 <= 6'd63; g6 <= 6'd63; b6 <= 6'd63; end
		else if (y < 120) begin
			case (x[8:5] )   // 12 bars of 32 pixels; use the first 8 colours
			4'd0:  begin r6 <= 6'd63; g6 <= 6'd63; b6 <= 6'd63; end
			4'd1:  begin r6 <= 6'd63; g6 <= 6'd63; b6 <= 6'd0;  end
			4'd2:  begin r6 <= 6'd0;  g6 <= 6'd63; b6 <= 6'd63; end
			4'd3:  begin r6 <= 6'd0;  g6 <= 6'd63; b6 <= 6'd0;  end
			4'd4:  begin r6 <= 6'd63; g6 <= 6'd0;  b6 <= 6'd63; end
			4'd5:  begin r6 <= 6'd63; g6 <= 6'd0;  b6 <= 6'd0;  end
			4'd6:  begin r6 <= 6'd0;  g6 <= 6'd0;  b6 <= 6'd63; end
			4'd7:  begin r6 <= 6'd32; g6 <= 6'd32; b6 <= 6'd32; end
			default: begin r6 <= 6'd0; g6 <= 6'd0; b6 <= 6'd0; end
			endcase
		end
		else if (y < 160) begin r6 <= x[8:3]; g6 <= x[8:3]; b6 <= x[8:3]; end    // grey ramp
		else if (y < 176) begin r6 <= (x[0] ^ y[0]) ? 6'd63 : 6'd0; g6 <= (x[0] ^ y[0]) ? 6'd63 : 6'd0; b6 <= (x[0] ^ y[0]) ? 6'd63 : 6'd0; end
		else begin r6 <= x[5] ? 6'd63 : 6'd0; g6 <= x[4] ? 6'd63 : 6'd0; b6 <= x[3] ? 6'd63 : 6'd0; end
	end
endmodule
