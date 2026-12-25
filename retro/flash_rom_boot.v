//
// flash_rom_boot.v - copies the Model I ROM from the board's SPI flash into the core's
// memory at power-up, as an "ioctl" byte stream (the same stream sd_loader makes).
//
//   flash 0x220000 .. +14336 bytes  ->  ioctl_index 0, ioctl_addr 0x0000-0x37FF
//
// One shot per power-up: starts when `start` (SDRAM ready) goes high, and ends in S_DONE
// until `reset`.  Single-bit SPI, command 0x03 (read), sequential, SCK = clk/2
// (about 21 MHz from the 42.43 MHz clk_sys).  Bytes are issued one per PACE clocks and
// only while ioctl_wait is low, like sd_loader, so the memory path sees the same timing.
//
// After the copy (or an abort) CS goes high and CLK, DI and CS are released to high-Z, so the
// ESP32 bootloader can write the flash while the core runs.  CS has a pull-up in the pin file.
//
// `rom_valid` is the "this looks like a ROM" check: byte 0 is not 0xFF (erased) and the first
// 256 bytes are not all one value.  `abort` (an SD load is under way) stops the copy and gives
// the bus to SD; it leaves rom_valid low.
//
// GPL-3.0-or-later, see ../LICENSE
//
module flash_rom_boot #(
	parameter [23:0] FLASH_ADDR = 24'h220000,
	parameter [15:0] ROM_LEN    = 16'd14336,
	parameter [5:0]  PACE       = 6'd48
) (
	input  wire        clk,
	input  wire        reset,
	input  wire        start,
	input  wire        abort,

	// flash pins (names as in the pin file; DI/DO are the flash chip's, so DI is our output)
	inout  wire        mspi_clk,
	inout  wire        mspi_cs,
	inout  wire        mspi_di,
	input  wire        mspi_do,

	// ioctl stream (index is always 0)
	output reg         ioctl_download,
	output reg  [15:0] ioctl_addr,
	output reg  [7:0]  ioctl_data,
	output reg         ioctl_wr,
	input  wire        ioctl_wait,

	output reg         done,         // copy finished or abandoned, pins released
	output reg         rom_valid     // copy finished and the data looks like a ROM
);

localparam [3:0] S_IDLE = 0, S_SETUP = 1, S_CMD = 2, S_RD = 3, S_PUT = 4, S_HOLD = 5, S_END = 6, S_REL = 7, S_DONE = 8;

reg [3:0]  state = S_IDLE;
reg        sck = 1'b0, cs_n = 1'b1, mosi = 1'b0;
reg        pins_oe = 1'b0;          // the core drives CLK, CS, DI only while this is set
reg [31:0] sh;
reg [4:0]  bitc;
reg [2:0]  rbit;
reg [7:0]  rx;
reg [5:0]  pace;
reg [7:0]  cnt;
reg [15:0] pos;
reg [7:0]  b0;
reg        differ;

assign mspi_clk = pins_oe ? sck  : 1'bz;
assign mspi_cs  = pins_oe ? cs_n : 1'bz;
assign mspi_di  = pins_oe ? mosi : 1'bz;

always @(posedge clk) begin
	ioctl_wr <= 1'b0;
	if (pace != 6'd63) pace <= pace + 6'd1;

	if (reset) begin
		state <= S_IDLE; pins_oe <= 1'b0; sck <= 1'b0; cs_n <= 1'b1; mosi <= 1'b0;
		ioctl_download <= 1'b0; ioctl_addr <= 16'd0; done <= 1'b0; rom_valid <= 1'b0; pace <= 6'd0;
	end else begin
		// an SD load takes the bus over: stop at once, leave rom_valid low
		if (abort && (state >= S_SETUP) && (state <= S_HOLD)) begin
			ioctl_download <= 1'b0; cs_n <= 1'b1; sck <= 1'b0; cnt <= 8'd0; state <= S_REL;
		end else
		case (state)
		S_IDLE: if (start) begin
			if (abort) begin done <= 1'b1; state <= S_DONE; end   // SD got there first: never touch the bus
			else begin
				pins_oe <= 1'b1; cs_n <= 1'b1; sck <= 1'b0; sh <= {8'h03, FLASH_ADDR};
				differ <= 1'b0; cnt <= 8'd0; state <= S_SETUP;
			end
		end
		S_SETUP: begin                       // CS high for a moment, then low (tSHSL / tCSS)
			cnt <= cnt + 8'd1;
			if (cnt == 8'd7)  cs_n <= 1'b0;
			if (cnt == 8'd15) begin bitc <= 5'd0; mosi <= sh[31]; state <= S_CMD; end
		end
		S_CMD: begin                         // 32 bits: command + address, MSB first, SPI mode 0
			if (!sck) sck <= 1'b1;
			else begin
				sck <= 1'b0; bitc <= bitc + 5'd1; sh <= {sh[30:0], 1'b0}; mosi <= sh[30];
				if (bitc == 5'd31) begin
					mosi <= 1'b0; rbit <= 3'd0; pos <= 16'd0; ioctl_download <= 1'b1; ioctl_addr <= 16'd0;
					pace <= 6'd0; state <= S_RD;
				end
			end
		end
		S_RD: begin                          // sample the flash on the SCK rising edge
			if (!sck) begin sck <= 1'b1; rx <= {rx[6:0], mspi_do}; end
			else begin
				sck <= 1'b0;
				rbit <= rbit + 3'd1;
				if (rbit == 3'd7) state <= S_PUT;
			end
		end
		S_PUT: if (pace >= PACE && !ioctl_wait) begin   // clock is parked low while we wait: flash is static
			ioctl_data <= rx; ioctl_addr <= pos; ioctl_wr <= 1'b1; pace <= 6'd0;
			if (pos == 16'd0) b0 <= rx;
			else if (pos < 16'd256 && rx != b0) differ <= 1'b1;
			pos <= pos + 16'd1;
			if (pos == ROM_LEN - 16'd1) begin cnt <= 8'd0; state <= S_HOLD; end
			else state <= S_RD;
		end
		S_HOLD: begin                        // let the consumer finish the last bytes
			if (cnt != 8'd255) begin if (!ioctl_wait) cnt <= cnt + 8'd1; end
			else state <= S_END;
		end
		S_END: begin
			ioctl_download <= 1'b0; cs_n <= 1'b1; sck <= 1'b0; cnt <= 8'd0;
			rom_valid <= (b0 != 8'hff) && differ;
			state <= S_REL;
		end
		S_REL: begin                         // CS high for 16 clocks, then let go of the pins
			cnt <= cnt + 8'd1;
			if (cnt == 8'd15) begin pins_oe <= 1'b0; done <= 1'b1; state <= S_DONE; end
		end
		default: ;
		endcase
	end
end

endmodule
