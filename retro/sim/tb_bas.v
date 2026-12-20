`timescale 1ns/1ps
module tb;
	reg clk=0, rst_n=0; always #11.8 clk=~clk;
	wire [12:0] sa; wire [1:0] sba, sdqm; wire [15:0] sdq; wire cs,ras,cas,we; wire ready;
	// SDRAM
	sdrammodel mdl(.clk(~clk),.cs_n(cs),.ras_n(ras),.cas_n(cas),.we_n(we),.ba(sba),.a(sa),.dqm(sdqm),.dq(sdq));
	wire [16:0] a_addr; wire a_we; wire [7:0] a_din, a_dout; wire a_stall;
	sdram16 dut(.clk(clk),.rst_n(rst_n),.ready(ready),.sd_addr(sa),.sd_ba(sba),.sd_dqm(sdqm),.sd_dq(sdq),
		.sd_cs_n(cs),.sd_ras_n(ras),.sd_cas_n(cas),.sd_we_n(we),
		.a_addr(a_addr),.a_we(a_we),.a_din(a_din),.a_dout(a_dout),.a_stall(a_stall),
		.b_addr(17'd0),.b_we(1'b0),.b_din(8'd0),.b_dout(),.b_stall());
	// SD stub: the 42 byte CMD file as source 1 (rsrc 4 of the real top)
	reg [7:0] file [0:511]; integer k;
	initial begin for (k=0;k<512;k=k+1) file[k]=0;
		// BAS file: FF, one line (ptr, number 10, "AB", 0), end 00 00
		file[0]=8'hff; file[1]=8'hf0; file[2]=8'h42; file[3]=8'h0a; file[4]=0; file[5]=8'h41; file[6]=8'h42; file[7]=0; file[8]=0; file[9]=0; end
	wire [2:0] sd_rd; wire [31:0] sd_lba;
	reg sd_busy=0, sd_done=0, strobe=0; reg [8:0] bidx=0; reg [7:0] bdata=0; reg [8:0] cnt=0; reg [1:0] st=0;
	always @(posedge clk) begin
		strobe<=0; sd_done<=0;
		case (st)
		0: if (|sd_rd) begin sd_busy<=1; cnt<=0; st<=1; end
		1: begin bidx<=cnt; bdata<=file[cnt]; strobe<=1; cnt<=cnt+1; if (cnt==511) st<=2; end
		2: begin sd_busy<=0; sd_done<=1; st<=3; end
		3: if (!(|sd_rd)) st<=0;
		endcase
	end
	reg [2:0] mnt=0; reg [31:0] isz=0;
	wire ioctl_download, ioctl_wr, ioctl_wait; wire [15:0] ioctl_index, ioctl_addr; wire [7:0] ioctl_data; wire busy, rom_loaded;
	sd_loader ld(.clk(clk),.reset(!ready),.sd_lba(sd_lba),.sd_rd(sd_rd),.sd_busy(sd_busy),.sd_done(sd_done),
		.sd_byte_index(bidx),.sd_rd_data(bdata),.sd_rd_byte_strobe(strobe),.img_mounted(mnt),.img_size(isz),
		.ioctl_download(ioctl_download),.ioctl_index(ioctl_index),.ioctl_addr(ioctl_addr),.ioctl_data(ioctl_data),
		.ioctl_wr(ioctl_wr),.ioctl_wait(ioctl_wait),.busy(busy),.rom_loaded(rom_loaded));
	// CPU stub: M1 low every 4th clock-ish
	reg [3:0] m1c=0; always @(posedge clk) m1c<=m1c+1; wire cpum1 = (m1c<4'd8);
	wire loader_wr, loader_download, execute_enable, cmd_wait; wire [15:0] loader_addr, execute_addr, exec_stack, dmin, dmax; wire [7:0] loader_data, din;
	cmd_loader cl(.clock(clk),.reset(!ready),.cpum1(cpum1),.erase_mem(1'b0),.ioctl_download(ioctl_download),.ioctl_wr(ioctl_wr),
		.ioctl_dout(ioctl_data),.ioctl_addr(ioctl_addr),.ioctl_index(ioctl_index),.ioctl_wait(cmd_wait),
		.loader_wr(loader_wr),.loader_download(loader_download),.loader_addr(loader_addr),.loader_data(loader_data),
		.mem_stall(a_stall),.loader_din(din),.execute_addr(execute_addr),.execute_enable(execute_enable),
		.execute_method(2'd0),.exec_stack(exec_stack),.dbg_min_addr(dmin),.dbg_max_addr(dmax));
	assign ioctl_wait = cmd_wait | a_stall;
	assign a_we = loader_download ? loader_wr : ((ioctl_index[7:1]==0) ? ioctl_wr : 1'b0);
	assign a_addr = loader_download ? {1'b0,loader_addr} : {|ioctl_index[7:0], ioctl_addr};
	assign a_din = loader_download ? loader_data : ioctl_data;
	assign din = a_dout;
	integer n=0;
	always @(posedge clk) if (execute_enable) begin n=n+1; if (n==1) $display("EXECUTE at %t addr=%h", $time, execute_addr); end
	initial begin
		#200 rst_n=1; wait(ready); #1000;
		mdl.mem[16'h40a4>>1] = 16'h42e9; mdl.mem[16'h40b0>>1] = 16'hff00; mdl.mem[16'h40b2>>1] = 16'h007f;
		@(posedge clk); mnt<=3'b010; isz<=10; @(posedge clk); @(posedge clk); mnt<=0;
		#3000000;
		$display("state: download=%b busy=%b ioctl_dl=%b index=%0d wait=%b stall=%b exec=%0d", loader_download, busy, ioctl_download, ioctl_index, cmd_wait, a_stall, n);
		for (k=0;k<20;k=k+1) $display("mem[%h]=%h", 16'h42e9+k, mdl.mem[(16'h42e9+k)>>1][((16'h42e9+k)%2)*8 +: 8]);
		$finish;
	end
endmodule
