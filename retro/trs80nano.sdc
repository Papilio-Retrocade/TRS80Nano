// clk_sys runs at 42.43 MHz; constrained tighter (45.5 MHz) to leave placement margin
create_clock -name clkin -period 37.037 -waveform {0 18} [get_ports {clk_in}]
create_clock -name clk_sys -period 22.0 -waveform {0 11} [get_nets {clk_sys}]
create_clock -name clk_pix5 -period 7.407 -waveform {0 3.7} [get_nets {clk_pix5}] -add
create_clock -name clk_pix -period 37.037 -waveform {0 18} [get_nets {clk_pix}] -add
# clk_pix is clk_pix5 / 5 (same PLL, CLKDIV), and both clock the OSER10 serializers: keep them
# in one group so their crossings are timed.  clk_sys <-> pixel clocks are crossed with
# synchronisers only.
set_clock_groups -asynchronous -group [get_clocks {clk_sys}] -group [get_clocks {clk_pix clk_pix5}]
report_timing -hold -from_clock [get_clocks {clk*}] -to_clock [get_clocks {clk*}] -max_paths 25 -max_common_paths 1
report_timing -setup -from_clock [get_clocks {clk*}] -to_clock [get_clocks {clk*}] -max_paths 25 -max_common_paths 1
