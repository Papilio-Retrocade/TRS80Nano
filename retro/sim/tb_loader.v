`timescale 1ns/1ps
// cmd_loader.sv checks: multi-record CMD, BAS relocation, erase.
// iverilog -g2012 retro/sim/tb_loader.v retro/sim/sdm.v retro/sdram16.v retro/sd_loader.v rtl/cmd_loader.sv
module tb;
	reg clk=0, rst_n=0; always #11.8 clk=~clk;
	wire [12:0] sa; wire [1:0] sba, sdqm; wire [15:0] sdq; wire cs,ras,cas,we; wire ready;
	sdrammodel mdl(.clk(~clk),.cs_n(cs),.ras_n(ras),.cas_n(cas),.we_n(we),.ba(sba),.a(sa),.dqm(sdqm),.dq(sdq));
	wire [16:0] a_addr; wire a_we; wire [7:0] a_din, a_dout; wire a_stall;
	sdram16 dut(.clk(clk),.rst_n(rst_n),.ready(ready),.sd_addr(sa),.sd_ba(sba),.sd_dqm(sdqm),.sd_dq(sdq),
		.sd_cs_n(cs),.sd_ras_n(ras),.sd_cas_n(cas),.sd_we_n(we),
		.a_addr(a_addr),.a_we(a_we),.a_din(a_din),.a_dout(a_dout),.a_stall(a_stall),
		.b_addr(17'd0),.b_we(1'b0),.b_din(8'd0),.b_dout(),.b_stall());
	reg [7:0] file [0:4095]; integer k;
	wire [2:0] sd_rd; wire [31:0] sd_lba;
	reg sd_busy=0, sd_done=0, strobe=0; reg [8:0] bidx=0; reg [7:0] bdata=0; reg [9:0] cnt=0; reg [1:0] st=0;
	always @(posedge clk) begin
		strobe<=0; sd_done<=0;
		case (st)
		0: if (|sd_rd) begin sd_busy<=1; cnt<=0; st<=1; end
		1: begin bidx<=cnt[8:0]; bdata<=file[sd_lba*512+cnt]; strobe<=1; cnt<=cnt+1; if (cnt==511) st<=2; end
		2: begin sd_busy<=0; sd_done<=1; st<=3; end
		3: if (!(|sd_rd)) st<=0;
		endcase
	end
	reg [2:0] mnt=0; reg [31:0] isz=0; reg erase=0; reg [1:0] meth=0;
	wire ioctl_download, ioctl_wr, ioctl_wait; wire [15:0] ioctl_index, ioctl_addr; wire [7:0] ioctl_data; wire busy, rom_loaded;
	sd_loader ld(.clk(clk),.reset(!ready),.sd_lba(sd_lba),.sd_rd(sd_rd),.sd_busy(sd_busy),.sd_done(sd_done),
		.sd_byte_index(bidx),.sd_rd_data(bdata),.sd_rd_byte_strobe(strobe),.img_mounted(mnt),.img_size(isz),
		.ioctl_download(ioctl_download),.ioctl_index(ioctl_index),.ioctl_addr(ioctl_addr),.ioctl_data(ioctl_data),
		.ioctl_wr(ioctl_wr),.ioctl_wait(ioctl_wait),.busy(busy),.rom_loaded(rom_loaded));
	reg [4:0] m1c=0; always @(posedge clk) m1c<=m1c+1; wire cpum1 = !(m1c==5'd3 || m1c==5'd4);
	wire loader_wr, loader_download, execute_enable, cmd_wait; wire [15:0] loader_addr, execute_addr, exec_stack, dmin, dmax; wire [7:0] loader_data, din;
	cmd_loader cl(.clock(clk),.reset(!ready),.cpum1(cpum1),.erase_mem(erase),.ioctl_download(ioctl_download),.ioctl_wr(ioctl_wr),
		.ioctl_dout(ioctl_data),.ioctl_addr({8'd0,ioctl_addr}),.ioctl_index(ioctl_index),.ioctl_wait(cmd_wait),
		.loader_wr(loader_wr),.loader_download(loader_download),.loader_addr(loader_addr),.loader_data(loader_data),
		.mem_stall(a_stall),.loader_din(din),.execute_addr(execute_addr),.execute_enable(execute_enable),
		.execute_method(meth),.exec_stack(16'h0),.dbg_min_addr(dmin),.dbg_max_addr(dmax),.iterations());
	assign ioctl_wait = cmd_wait | a_stall;
	assign a_we = loader_download ? loader_wr : ((ioctl_index[7:1]==0) ? ioctl_wr : 1'b0);
	assign a_addr = loader_download ? {1'b0,loader_addr} : {|ioctl_index[7:0], ioctl_addr};
	assign a_din = loader_download ? loader_data : ioctl_data;
	assign din = a_dout;
	function [7:0] rd(input [15:0] ad); rd = mdl.mem[ad>>1][ad[0]*8 +: 8]; endfunction
	task wr(input [15:0] ad, input [7:0] v); begin mdl.mem[ad>>1][ad[0]*8 +: 8] = v; end endtask
	integer err=0, nexe=0; reg [15:0] lastexe;
	always @(posedge clk) if (execute_enable) begin nexe=nexe+1; lastexe=execute_addr;
		if (cpum1) begin err=err+1; $display("FAIL execute pulse outside M1"); end end
	task expect8(input [15:0] ad, input [7:0] v, input [8*28-1:0] what); begin
		if (rd(ad)!==v) begin err=err+1; $display("FAIL %0s: [%h]=%h want %h", what, ad, rd(ad), v); end end endtask
	task load(input integer n); begin
		@(posedge clk); mnt<=3'b010; isz<=n; @(posedge clk); @(posedge clk); mnt<=0;
		wait(ioctl_download); wait(!ioctl_download); wait(!loader_download && cl.state==0); #20000; end endtask
	integer p, i, base;
	initial begin
		#200 rst_n=1; wait(ready); #1000;
		// ---- 1. CMD: name record, a 256-byte block (len 0 -> 254 data bytes), a short block, entry
		for (k=0;k<4096;k=k+1) file[k]=0;
		p=0;
		file[p]=8'h05; file[p+1]=3; file[p+2]="A"; file[p+3]="B"; file[p+4]="C"; p=p+5;
		file[p]=8'h01; file[p+1]=8'h00; file[p+2]=8'h00; file[p+3]=8'h60; p=p+4;
		for (i=0;i<254;i=i+1) file[p+i]=i; p=p+254;
		file[p]=8'h01; file[p+1]=5; file[p+2]=8'h00; file[p+3]=8'h70; file[p+4]=8'hAA; file[p+5]=8'hBB; file[p+6]=8'hCC; p=p+7;
		file[p]=8'h02; file[p+1]=2; file[p+2]=8'h34; file[p+3]=8'h12; p=p+4;
		file[p]=8'h99; p=p+1;                                   // junk after the end
		meth=0; load(p);
		for (i=0;i<254;i=i+1) expect8(16'h6000+i, i, "cmd block 1");
		expect8(16'h60FE, 8'hAD, "cmd block 1 end");
		expect8(16'h7000, 8'hAA, "cmd block 2"); expect8(16'h7002, 8'hCC, "cmd block 2");
		if (nexe!==1 || lastexe!==16'h1234) begin err=err+1; $display("FAIL cmd execute n=%0d addr=%h", nexe, lastexe); end
		if (dmin!==16'h6000 || dmax!==16'h7002) begin err=err+1; $display("FAIL dbg range %h-%h", dmin, dmax); end
		// ---- 2. same file, method None: loads, no start
		meth=2; nexe=0; wr(16'h7000, 8'h00); load(p);
		expect8(16'h7000, 8'hAA, "cmd none load");
		if (nexe!==0) begin err=err+1; $display("FAIL method None started the program"); end
		// ---- 3. BAS: two lines saved at 42E9, loaded with TXTTAB = 5200
		wr(16'h40A4, 8'h00); wr(16'h40A5, 8'h52); wr(16'h40B1, 8'hFF); wr(16'h40B2, 8'h7F);
		for (k=0;k<4096;k=k+1) file[k]=0;
		// FF | F0 42 0A 00 'A' 'B' 00 | F8 42 14 00 'C' 'D' 'E' 00 | 00 00
		file[0]=8'hFF; file[1]=8'hF0; file[2]=8'h42; file[3]=8'h0A; file[4]=0; file[5]="A"; file[6]="B"; file[7]=0;
		file[8]=8'hF8; file[9]=8'h42; file[10]=8'h14; file[11]=0; file[12]="C"; file[13]="D"; file[14]="E"; file[15]=0;
		file[16]=0; file[17]=0;
		meth=0; nexe=0; load(18);
		expect8(16'h5200, 8'h07, "bas ptr1 lo"); expect8(16'h5201, 8'h52, "bas ptr1 hi");
		expect8(16'h5202, 8'h0A, "bas line 10"); expect8(16'h5204, "A", "bas text");
		expect8(16'h5206, 8'h00, "bas eol1");
		expect8(16'h5207, 8'h0F, "bas ptr2 lo"); expect8(16'h5208, 8'h52, "bas ptr2 hi");
		expect8(16'h5209, 8'h14, "bas line 20"); expect8(16'h520D, "E", "bas text 2");
		expect8(16'h520F, 8'h00, "bas end lo"); expect8(16'h5210, 8'h00, "bas end hi");
		expect8(16'h40F9, 8'h11, "VARTAB lo"); expect8(16'h40FA, 8'h52, "VARTAB hi");
		expect8(16'h40FB, 8'h11, "ARYTAB lo"); expect8(16'h40FD, 8'h11, "STREND lo"); expect8(16'h40FE, 8'h52, "STREND hi");
		if (nexe!==0) begin err=err+1; $display("FAIL BAS started a program"); end
		// ---- 4. BAS that does not fit below MEMSIZ (5208): cut after line 1
		wr(16'h40B1, 8'h08); wr(16'h40B2, 8'h52); wr(16'h40F9, 8'h00);
		load(18);
		expect8(16'h5207, 8'h00, "bas cut end lo"); expect8(16'h5208, 8'h00, "bas cut end hi");
		expect8(16'h40F9, 8'h09, "bas cut VARTAB");
		// ---- 5. erase
		wr(16'h3FFF, 8'h5A); wr(16'h4000, 8'h11); wr(16'h9000, 8'h22); wr(16'hFFFF, 8'h33);
		@(posedge clk); erase<=1; repeat(5) @(posedge clk); erase<=0;
		wait(loader_download); wait(!loader_download); #1000;
		expect8(16'h3FFF, 8'h5A, "erase keeps 3FFF"); expect8(16'h4000, 8'h00, "erase 4000");
		expect8(16'h9000, 8'h00, "erase 9000"); expect8(16'hFFFF, 8'h00, "erase FFFF");
		$display("loader: %0d failures", err); $finish;
	end
endmodule
