`timescale 1ns/1ps
//
// tb_flash_boot.v - flash_rom_boot against a model of the SPI flash.
// All data is made up (an LFSR), no ROM bytes.
//
//   iverilog -g2012 -o tb_flash_boot.vvp retro/sim/tb_flash_boot.v retro/flash_rom_boot.v && vvp tb_flash_boot.vvp
//
// Cases (MODE):
//   0  valid image, consumer stalls at random          -> 14336 bytes in order, rom_valid, pins released
//   1  erased flash (all 0xFF)                         -> copied, rom_valid low
//   2  byte 0 is 0xFF, rest varied                     -> rom_valid low
//   3  first 256 bytes all one (non-FF) value          -> rom_valid low
//   4  valid image, abort (SD load) after ~1000 bytes  -> stops, pins released, rom_valid low
//   5  valid image, abort already set at start         -> never touches the bus
//   6  data differs only after byte 255 (still valid)  -> rom_valid high  (byte 0 and bytes 1..255 differ)
//
module spi_flash_model #(parameter MODE = 0) (
	input  wire sck, input wire cs_n, input wire di, output wire do_
);
	localparam BASE = 24'h220000;
	reg [7:0] mem [0:24'h223FFF];
	integer i;
	reg [31:0] lfsr;
	initial begin
		for (i = 0; i < 24'h220000; i = i + 1) mem[i] = 8'hA5;           // neighbour: must never be read
		lfsr = 32'h1234_5678 + MODE;
		for (i = 0; i < 16384; i = i + 1) begin
			lfsr = {lfsr[30:0], lfsr[31] ^ lfsr[21] ^ lfsr[1] ^ lfsr[0]};
			mem[BASE + i] = lfsr[15:8];
		end
		if (MODE == 1) for (i = 0; i < 16384; i = i + 1) mem[BASE + i] = 8'hFF;
		if (MODE == 2) mem[BASE] = 8'hFF;
		if (MODE == 3) for (i = 0; i < 256; i = i + 1) mem[BASE + i] = 8'h3C;
		if (MODE == 6) begin mem[BASE] = 8'hF3; mem[BASE + 1] = 8'h01; end
		for (i = 14336; i < 16384; i = i + 1) mem[BASE + i] = 8'hFF;      // padding, as the Loader writes it
	end

	reg [5:0]  nbits = 0;
	reg [31:0] shin  = 0;
	reg [23:0] addr  = 0;
	reg        reading = 0;
	reg        dout = 1'bz;
	reg        bad_cmd = 0;
	integer    reads_below = 0;
	assign #6 do_ = (cs_n) ? 1'bz : dout;

	always @(negedge cs_n) begin nbits = 0; reading = 0; dout = 1'bz; end
	always @(posedge cs_n) begin reading = 0; end
	always @(posedge sck) if (!cs_n && !reading) begin
		shin = {shin[30:0], di}; nbits = nbits + 1;
		if (nbits == 32) begin
			if (shin[31:24] != 8'h03) bad_cmd = 1;
			addr = shin[23:0]; reading = 1; nbits = 0;
		end
	end
	// data changes after the falling edge, bit 7 first
	always @(negedge sck) if (!cs_n && reading) begin
		if (addr < BASE) reads_below = reads_below + 1;
		dout = mem[addr][7 - nbits];
		nbits = nbits + 1;
		if (nbits == 8) begin nbits = 0; addr = addr + 1; end
	end
endmodule

module flash_case #(parameter MODE = 0) (input wire clk, output reg finished, output reg pass);
	reg reset = 1, start = 0, abort = 0;
	tri  mspi_clk;
	tri1 mspi_cs;               // pulled up, as in the pin file
	tri  mspi_di;
	wire mspi_do;
	wire        dl, wr, valid, done;
	wire [15:0] addr; wire [7:0] data;
	reg         wait_ = 0;

	flash_rom_boot dut (.clk(clk), .reset(reset), .start(start), .abort(abort),
		.mspi_clk(mspi_clk), .mspi_cs(mspi_cs), .mspi_di(mspi_di), .mspi_do(mspi_do),
		.ioctl_download(dl), .ioctl_addr(addr), .ioctl_data(data), .ioctl_wr(wr), .ioctl_wait(wait_),
		.done(done), .rom_valid(valid));

	spi_flash_model #(.MODE(MODE)) flash (.sck(mspi_clk), .cs_n(mspi_cs), .di(mspi_di), .do_(mspi_do));

	// consumer: random stalls after each byte, like the SDRAM write path
	reg [31:0] r = 32'hACE1_0000 + MODE;
	integer count = 0, errors = 0, stall = 0;
	reg [7:0] seen [0:16383];
	reg [15:0] expect_addr = 0;
	reg dl_seen = 0;
	always @(posedge clk) begin
		r <= {r[30:0], r[31] ^ r[21] ^ r[1] ^ r[0]};
		if (stall > 0) begin stall <= stall - 1; wait_ <= 1; end
		else wait_ <= 0;
		if (wr) begin
			if (wait_) begin errors = errors + 1; $display("case %0d: wr while ioctl_wait", MODE); end
			if (!dl)   begin errors = errors + 1; $display("case %0d: wr without ioctl_download", MODE); end
			if (addr !== expect_addr) begin errors = errors + 1; if (errors < 5) $display("case %0d: addr %0d expected %0d", MODE, addr, expect_addr); end
			seen[addr] = data; count = count + 1; expect_addr = expect_addr + 1;
			if (MODE == 0 || MODE == 6) stall <= r[3:0];
			if (MODE == 4 && count == 1000) abort <= 1;
		end
		if (dl) dl_seen <= 1;
	end

	integer k, nexp;
	reg [7:0] exp_b;
	initial begin
		finished = 0; pass = 0;
		repeat (10) @(posedge clk);
		reset = 0;
		repeat (10) @(posedge clk);
		if (MODE == 5) abort = 1;
		start = 1;
		wait (done);
		repeat (50) @(posedge clk);
		// ---- checks ----
		if (dl) begin errors = errors + 1; $display("case %0d: ioctl_download still high", MODE); end
		if (dut.pins_oe !== 1'b0 || mspi_clk !== 1'bz || mspi_di !== 1'bz || mspi_cs !== 1'b1) begin
			errors = errors + 1; $display("case %0d: pins not released (clk=%b cs=%b di=%b)", MODE, mspi_clk, mspi_cs, mspi_di);
		end
		if (flash.bad_cmd) begin errors = errors + 1; $display("case %0d: flash saw a command other than 0x03", MODE); end
		if (flash.reads_below != 0) begin errors = errors + 1; $display("case %0d: flash read below 0x220000", MODE); end
		case (MODE)
		0, 1, 2, 3, 6: begin
			if (count != 14336) begin errors = errors + 1; $display("case %0d: %0d bytes, expected 14336", MODE, count); end
			for (k = 0; k < 14336; k = k + 1)
				if (seen[k] !== flash.mem[24'h220000 + k]) begin
					errors = errors + 1; if (errors < 5) $display("case %0d: byte %0d is %h, flash has %h", MODE, k, seen[k], flash.mem[24'h220000 + k]);
				end
			if (MODE == 0 || MODE == 6) begin if (valid !== 1'b1) begin errors = errors + 1; $display("case %0d: rom_valid low", MODE); end end
			else if (valid !== 1'b0) begin errors = errors + 1; $display("case %0d: rom_valid high", MODE); end
		end
		4: begin
			if (count >= 14336 || count < 1000) begin errors = errors + 1; $display("case 4: %0d bytes", count); end
			if (valid !== 1'b0) begin errors = errors + 1; $display("case 4: rom_valid high after abort"); end
		end
		5: begin
			if (count != 0 || dl_seen) begin errors = errors + 1; $display("case 5: copy started despite abort"); end
			if (valid !== 1'b0) begin errors = errors + 1; $display("case 5: rom_valid high"); end
		end
		endcase
		pass = (errors == 0);
		$display("case %0d: %s (%0d bytes, rom_valid=%b)", MODE, pass ? "PASS" : "FAIL", count, valid);
		finished = 1;
	end
endmodule

module tb_flash_boot;
	reg clk = 0;
	always #11.78 clk = ~clk;                // 42.43 MHz
	wire [6:0] fin, ok;
	flash_case #(0) c0 (clk, fin[0], ok[0]);
	flash_case #(1) c1 (clk, fin[1], ok[1]);
	flash_case #(2) c2 (clk, fin[2], ok[2]);
	flash_case #(3) c3 (clk, fin[3], ok[3]);
	flash_case #(4) c4 (clk, fin[4], ok[4]);
	flash_case #(5) c5 (clk, fin[5], ok[5]);
	flash_case #(6) c6 (clk, fin[6], ok[6]);
	initial begin
		wait (&fin);
		#100;
		if (&ok) $display("ALL PASS"); else $display("FAILED (%b)", ok);
		$finish;
	end
	initial begin #100_000_000; $display("TIMEOUT"); $finish; end   // 100 ms
endmodule
