`timescale 1ns/1ps
module dbg;
 always @(tb.dut.ev_tgl) if ($time>50000000) $display("t=%0t EV vy=%0d fl=%0d tgt=%0d h=%0d lp=%0d", $time, tb.vy, tb.dut.fl, tb.dut.target, tb.dut.h_len, tb.dut.lp);
 always @(posedge tb.dut.clk_pix) if (tb.dut.hdmi_i.cx==0 && tb.dut.hdmi_i.cy==0 && $time>50000000) $display("t=%0t cy=0 vy=%0d", $time, tb.vy);
endmodule
