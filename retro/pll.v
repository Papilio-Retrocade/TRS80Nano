//
// pll.v - clocks for the TRS80Nano Retrocade top (27 MHz in)
//   clk_sys  42.4286 MHz  (27 * 11 / 7)    VCO 679 MHz
//   clk_pix5 135 MHz      (27 * 5)         VCO 540 MHz
//   clk_pix  27 MHz       (clk_pix5 / 5, CLKDIV)
//
module trs_pll (
	input  wire clk_in,
	output wire clk_sys,
	output wire clk_pix5,
	output wire clk_pix,
	output wire locked
);

wire lock_a, lock_b;

rPLL #(
	.FCLKIN("27"), .DEVICE("GW2A-18C"),
	.DYN_IDIV_SEL("false"), .IDIV_SEL(6),
	.DYN_FBDIV_SEL("false"), .FBDIV_SEL(10),
	.DYN_ODIV_SEL("false"), .ODIV_SEL(16),
	.PSDA_SEL("0000"), .DYN_DA_EN("false"), .DUTYDA_SEL("1000"),
	.CLKOUT_FT_DIR(1'b1), .CLKOUTP_FT_DIR(1'b1),
	.CLKOUT_DLY_STEP(0), .CLKOUTP_DLY_STEP(0),
	.CLKFB_SEL("internal"), .CLKOUT_BYPASS("false"),
	.CLKOUTP_BYPASS("false"), .CLKOUTD_BYPASS("false"),
	.DYN_SDIV_SEL(2), .CLKOUTD_SRC("CLKOUT"), .CLKOUTD3_SRC("CLKOUT")
) pll_sys (
	.CLKOUT(clk_sys), .LOCK(lock_a), .CLKOUTP(), .CLKOUTD(), .CLKOUTD3(),
	.RESET(1'b0), .RESET_P(1'b0), .CLKIN(clk_in), .CLKFB(1'b0),
	.FBDSEL(6'b0), .IDSEL(6'b0), .ODSEL(6'b0),
	.PSDA(4'b0), .DUTYDA(4'b0), .FDLY(4'b0)
);

rPLL #(
	.FCLKIN("27"), .DEVICE("GW2A-18C"),
	.DYN_IDIV_SEL("false"), .IDIV_SEL(0),
	.DYN_FBDIV_SEL("false"), .FBDIV_SEL(4),
	.DYN_ODIV_SEL("false"), .ODIV_SEL(4),
	.PSDA_SEL("0000"), .DYN_DA_EN("false"), .DUTYDA_SEL("1000"),
	.CLKOUT_FT_DIR(1'b1), .CLKOUTP_FT_DIR(1'b1),
	.CLKOUT_DLY_STEP(0), .CLKOUTP_DLY_STEP(0),
	.CLKFB_SEL("internal"), .CLKOUT_BYPASS("false"),
	.CLKOUTP_BYPASS("false"), .CLKOUTD_BYPASS("false"),
	.DYN_SDIV_SEL(2), .CLKOUTD_SRC("CLKOUT"), .CLKOUTD3_SRC("CLKOUT")
) pll_hdmi (
	.CLKOUT(clk_pix5), .LOCK(lock_b), .CLKOUTP(), .CLKOUTD(), .CLKOUTD3(),
	.RESET(1'b0), .RESET_P(1'b0), .CLKIN(clk_in), .CLKFB(1'b0),
	.FBDSEL(6'b0), .IDSEL(6'b0), .ODSEL(6'b0),
	.PSDA(4'b0), .DUTYDA(4'b0), .FDLY(4'b0)
);

assign locked = lock_a & lock_b;

CLKDIV #(.DIV_MODE("5"), .GSREN("false")) div5 (
	.CLKOUT(clk_pix), .HCLKIN(clk_pix5), .RESETN(lock_b), .CALIB(1'b0)
);

endmodule
