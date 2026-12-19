//
// video_out.v - TRS-80 video (15.6 kHz, ~672x264) to 720x480p HDMI
//
// Source side (clk_sys): every active line is written into one of 8 line
// buffers.  Sink side (27 MHz pixel clock): each source line is read twice
// (line doubling), centred, and run through the OSD into the HDMI encoder.
// The HDMI frame is restarted at a fixed number of source lines after the
// source's first active line (sync_req); the frame rate therefore follows
// the source's, and the vertical counter holds in blanking between frames.
//
// Written for the TRS80Nano Retrocade port (GPL-3.0-or-later).
//
module video_out (
	input  wire        clk_sys,
	input  wire        clk_pix,        // 27 MHz
	input  wire        clk_pix5,       // 135 MHz
	input  wire        rst_n,

	// source video, clk_sys domain
	input  wire        ce_pix,
	input  wire [5:0]  r6, g6, b6,
	input  wire        hblank, vblank,

	// OSD data from the MCU (clk_sys domain)
	input  wire        mcu_start,
	input  wire        mcu_osd_strobe,
	input  wire [7:0]  mcu_data,
	output wire        osd_status,

	// 1 bit style audio / sound (clk_sys domain), signed 16 bit
	input  wire [15:0] audio,

	// 0 = no scanlines, 1..3 = darker second line of each pair
	input  wire [1:0]  scanlines,

	output wire        tmds_clk_n, tmds_clk_p,
	output wire [2:0]  tmds_d_n,  tmds_d_p
);

// ------------------------------------------------------------------
// write side, clk_sys
// ------------------------------------------------------------------
reg [17:0] lbuf [0:8191];            // 8 slots x 1024 pixels

reg        hb_d = 1'b0, vb_d = 1'b0;
reg [10:0] wx = 0;
reg [2:0]  wslot = 0;
reg [8:0]  wline = 0;
reg        wrote = 0;
reg [10:0] w_len = 0;                    // width of the last complete line
reg [8:0]  h_len = 0;                    // height of the last complete frame
reg        ev_tgl = 0;

wire       pix_valid = ce_pix && !hblank && !vblank;
// The HDMI frame must start (240-H)/2 source lines *before* the first active
// line when H < 240 (top margin), or (H-240)/2 lines after it when H > 240
// (cropped).  Counted in line ends since the first active line; a target
// <= 0 falls into the blanking at the end of the previous frame.
reg [9:0]  fl = 0;                       // line ends since the first active line
reg [9:0]  lp = 0;                       // lines per source frame (measured)
wire [8:0] skip = (h_len > 9'd240) ? ((h_len - 9'd240) >> 1) : 9'd0;
wire [8:0] pre  = (h_len < 9'd240) ? ((9'd240 - h_len) >> 1) : 9'd0;
wire signed [11:0] tgt_s = 12'sd2 + $signed({3'b000, skip}) - $signed({3'b000, pre});
wire [9:0] target = (tgt_s <= 0) ? (lp + tgt_s[9:0]) : tgt_s[9:0];

always @(posedge clk_sys) begin
	hb_d <= hblank;
	vb_d <= vblank;

	if (pix_valid) begin
		lbuf[{wslot, wx[9:0]}] <= {r6, g6, b6};
		wx <= wx + 11'd1;
		wrote <= 1'b1;
	end

	// end of a line (active or blank)
	if (hblank && !hb_d) begin
		fl <= fl + 10'd1;
		if (fl + 10'd1 == target) ev_tgl <= ~ev_tgl;
	end
	// end of an active line
	if (hblank && !hb_d && wrote) begin
		w_len  <= wx;
		wline  <= wline + 9'd1;
		wslot  <= wslot + 3'd1;
		wrote  <= 1'b0;
	end
	// start of the next line
	if (!hblank && hb_d) wx <= 11'd0;

	// start of the next frame's first active line
	if (!vblank && vb_d) begin
		lp <= fl;
		fl <= 10'd0;
	end
	// end of frame
	if (vblank && !vb_d) begin
		h_len <= wline;
		wline <= 9'd0;
		wslot <= 3'd0;
	end
end

// ------------------------------------------------------------------
// sink side, clk_pix
// ------------------------------------------------------------------
reg [2:0] ev_sync = 0;
always @(posedge clk_pix) ev_sync <= {ev_sync[1:0], ev_tgl};
wire ev_edge = ev_sync[2] ^ ev_sync[1];

reg        sync_req;
reg        locked, relock;
reg [10:0] rW;
reg [8:0]  rH;
reg [10:0] idle;                      // lines since the last restart

wire [10:0] cx;
wire [9:0]  cy;
wire        hs_n, vs_n;

wire eol = (cx == 11'd857);

// The source frame is exactly NLINES HDMI lines long (673 x 260 pixel clocks
// of clk_sys/4 plus a pad, videoctrl.vhd, against a 27 MHz pixel clock, both
// from the same crystal), so
// once the first source frame has set the phase the HDMI frame free-runs at a
// constant NLINES lines.  A source event that lands far from the expected
// place (mode change, core restart) just re-locks.  Restarting every frame
// from the source event made the frame length jump by a line now and then.
localparam [10:0] NLINES = 11'd525;
wire signed [11:0] dpos = (idle >= 11'd262) ? ($signed({1'b0, idle}) - 12'sd525) : $signed({1'b0, idle});
wire ev_far = (dpos > 12'sd2) || (dpos < -12'sd2);

always @(posedge clk_pix) begin
	if (!rst_n) begin
		sync_req <= 1'b0; idle <= 11'd0; rW <= 11'd0; rH <= 9'd0;
		locked <= 1'b0; relock <= 1'b0;
	end else begin
		if (ev_edge && (!locked || ev_far)) begin sync_req <= 1'b1; relock <= 1'b1; end
		if (eol) begin
			if (sync_req) begin
				sync_req <= 1'b0; idle <= 11'd0;
				rW <= w_len; rH <= h_len;
				if (relock) begin locked <= 1'b1; relock <= 1'b0; end
			end else begin
				idle <= idle + 11'd1;
				if (locked) begin
					if (idle == NLINES - 11'd2) sync_req <= 1'b1;   // constant length frame
				end else if (idle == 11'd700) sync_req <= 1'b1;     // no source: free-run
			end
		end
	end
end

// next-pixel position
wire [10:0] cx_n = eol ? 11'd0 : cx + 11'd1;
wire [9:0]  cy_n = !eol ? cy : (sync_req ? 10'd0 : ((cy == 10'd524) ? cy : cy + 10'd1));

// vertical: vpos = cy_n + H - 240, source line = vpos / 2
wire signed [11:0] vpos = $signed({2'b00, cy_n}) + $signed({3'b000, rH}) - 12'sd240;
wire        v_ok  = (cy_n < 10'd480) && (vpos >= 0) && (vpos < $signed({2'b00, rH, 1'b0}));
wire [8:0]  srow  = vpos[9:1];
// horizontal: centre
wire signed [11:0] xoff = (12'sd720 - $signed({1'b0, rW})) >>> 1;
wire signed [11:0] hx   = $signed({1'b0, cx_n}) - xoff;
wire        h_ok  = (cx_n < 11'd720) && (hx >= 0) && (hx < $signed({1'b0, rW}));

reg [17:0] pix;
reg        pix_ok, row_odd;
always @(posedge clk_pix) begin
	pix     <= lbuf[{srow[2:0], hx[9:0]}];
	pix_ok  <= v_ok && h_ok;
	row_odd <= vpos[0];
end

// scanlines: the second HDMI line of each source line is dimmed
wire [5:0] pr = pix[17:12], pg = pix[11:6], pb = pix[5:0];
function [5:0] dim(input [5:0] v, input [1:0] s);
	case (s)
	2'd0: dim = v;
	2'd1: dim = v - (v >> 2);
	2'd2: dim = v >> 1;
	default: dim = v >> 2;
	endcase
endfunction
wire [5:0] sr = row_odd ? dim(pr, scanlines) : pr;
wire [5:0] sg = row_odd ? dim(pg, scanlines) : pg;
wire [5:0] sb = row_odd ? dim(pb, scanlines) : pb;
wire [5:0] vr = pix_ok ? sr : 6'd0, vg = pix_ok ? sg : 6'd0, vb = pix_ok ? sb : 6'd0;

// ------------------------------------------------------------------
// OSD (MCU strobes cross from clk_sys with a toggle handshake)
// ------------------------------------------------------------------
reg        o_tgl = 0;
reg [7:0]  o_data;
reg        o_start;
always @(posedge clk_sys) begin
	if (mcu_osd_strobe) begin
		o_tgl   <= ~o_tgl;
		o_data  <= mcu_data;
		o_start <= mcu_start;
	end
end
reg [3:0] o_sync = 0;
always @(posedge clk_pix) o_sync <= {o_sync[2:0], o_tgl};
wire o_strobe = o_sync[3] ^ o_sync[2];

wire [5:0] or_, og, ob;
osd_u8g2 osd (
	.clk(clk_pix), .reset(!rst_n),
	.data_in_strobe(o_strobe), .data_in_start(o_start), .data_in(o_data),
	.hs(hs_n), .vs(vs_n),
	.r_in(vr), .g_in(vg), .b_in(vb),
	.r_out(or_), .g_out(og), .b_out(ob),
	.osd_status(osd_status)
);

// ------------------------------------------------------------------
// audio clock (48 kHz) and sample crossing
// ------------------------------------------------------------------
reg        clk_audio;
reg [8:0]  aclk_cnt;
always @(posedge clk_pix) begin
	if (aclk_cnt < 9'd280) aclk_cnt <= aclk_cnt + 9'd1;
	else begin aclk_cnt <= 9'd0; clk_audio <= ~clk_audio; end
end
reg [15:0] a1, a2;
always @(posedge clk_pix) begin a1 <= audio; a2 <= a1; end

wire [2:0] tmds;
wire       tmds_clock;

hdmi #(
	.AUDIO_RATE(48000),
	.AUDIO_BIT_WIDTH(16),
	.VENDOR_NAME({"TRS80", 24'd0}),
	.PRODUCT_DESCRIPTION({"Retrocade", 56'd0})
) hdmi_i (
	.clk_pixel_x5(clk_pix5),
	.clk_pixel(clk_pix),
	.clk_audio(clk_audio),
	.reset(!rst_n),
	.sync_req(sync_req && eol),
	.rgb({or_, 2'b00, og, 2'b00, ob, 2'b00}),
	.cx_o(cx), .cy_o(cy), .hs_o(hs_n), .vs_o(vs_n),
	.audio_sample_word({a2, a2}),
	.tmds(tmds),
	.tmds_clock(tmds_clock)
);

ELVDS_OBUF tmds_bufds [3:0] (
	.I({tmds_clock, tmds}),
	.O({tmds_clk_p, tmds_d_p}),
	.OB({tmds_clk_n, tmds_d_n})
);

endmodule
