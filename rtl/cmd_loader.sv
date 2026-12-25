//
// cmd_loader.sv - load TRS-80 /CMD and Level II /BAS files into memory,
//                 and clear user memory on request
//
// Copyright (c) 2026 Papilio Labs (TRS80Nano Retrocade port)
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See LICENSE.
//
// Written new for TRS80Nano from the published file formats. It replaces an
// earlier module of the same name that had a non-commercial licence; no code
// was taken from it. The port list is kept so the core top is unchanged.
//
// Input: the file as a byte stream (ioctl_*). ioctl_index[5:0] == INDEX selects
// this loader; ioctl_index[7:6] is the file type: 0 = CMD, 1 = BAS.
//
// CMD ("load module") format: records of  type, length, data[length]
//   type 01  object code. length counts the 2 address bytes; 0, 1, 2 mean
//            256, 257, 258. Data: load address (low, high), then the bytes.
//   type 02  transfer address (low, high). Ends the file.
//   type 03  end of file without a transfer address.
//   other    (05 name, 1F copyright, ...) skipped by their length.
// After the file, the program is started according to execute_method:
//   0 CAS (SP = 0x4200), 1 JMP (SP kept), 2 None (load only); see z80_regset.
// The start is done while the CPU runs, in the clock after its M1 output goes
// low, so the opcode fetch already uses the new program counter.
//
// BAS format (Level II, tokenised): 0xFF, then lines of
//   next-line pointer (2), line number (2), text, 0x00;  program end = 00 00.
// The program goes to the address in TXTTAB (0x40A4), so it also works under
// Disk BASIC. Next-line pointers are rebuilt for the new place, and the end
// pointers 0x40F9, 0x40FB, 0x40FD are set, as BASIC's own CLOAD does. A program
// that would pass MEMSIZ (0x40B1), end marker included, is cut at the last
// whole line.
//
// erase_mem (rising edge): write 0x00 to 0x4000-0xFFFF.
//
// Memory: the core's download port; a write is a one clock loader_wr pulse,
// mem_stall high means the previous access has not finished. The CPU is held
// while loader_download is high.
//

module cmd_loader
#( parameter
	DATA  = 8,
	ADDR  = 16,
	INDEX = 2
)
(
	input  wire              clock, reset,
	input  wire              cpum1,           // CPU M1 output, active low
	input  wire              erase_mem,

	input  wire              ioctl_download,
	input  wire [15:0]       ioctl_index,
	input  wire              ioctl_wr,
	input  wire [DATA-1:0]   ioctl_dout,
	input  wire [23:0]       ioctl_addr,
	output logic             ioctl_wait,

	output logic             loader_wr,
	output logic             loader_download,
	output logic [ADDR-1:0]  loader_addr,
	output logic [DATA-1:0]  loader_data,
	input  wire              mem_stall,
	input  wire  [DATA-1:0]  loader_din,
	output logic [ADDR-1:0]  execute_addr,
	output logic             execute_enable,
	input  wire  [1:0]       execute_method,
	input  wire  [ADDR-1:0]  exec_stack,      // not needed here, kept for the port list
	output logic [ADDR-1:0]  dbg_min_addr,
	output logic [ADDR-1:0]  dbg_max_addr,

	output logic [31:0]      iterations
);

localparam [15:0] TXTTAB = 16'h40A4, MEMSIZ = 16'h40B1,
                  VARTAB = 16'h40F9, ARYTAB = 16'h40FB, STREND = 16'h40FD;

localparam [5:0] S_IDLE = 6'd0,
	S_WR = 6'd1,
	S_WR1 = 6'd2,
	S_WR2 = 6'd3,
	S_RD = 6'd4,
	S_RD1 = 6'd5,
	S_RD2 = 6'd6,
	S_CMD = 6'd7,
	S_BAS_RD0 = 6'd8,
	S_BAS_RD1 = 6'd9,
	S_BAS_RD2 = 6'd10,
	S_BAS_RD3 = 6'd11,
	S_BAS_RD4 = 6'd12,
	S_BAS = 6'd13,
	S_BAS_PTR1 = 6'd14,
	S_BAS_PTR2 = 6'd15,
	S_BAS_END1 = 6'd16,
	S_BAS_END2 = 6'd17,
	S_BAS_END3 = 6'd18,
	S_BAS_END4 = 6'd19,
	S_BAS_END5 = 6'd20,
	S_BAS_END6 = 6'd21,
	S_BAS_END7 = 6'd22,
	S_BAS_DONE = 6'd23,
	S_FINISH = 6'd24,
	S_EXEC_WAIT = 6'd25,
	S_ERASE = 6'd26,
	S_ERASE1 = 6'd27;

reg  [5:0] state = S_IDLE, ret = S_IDLE;

// CMD parser
localparam [2:0] C_TYPE = 3'd0,
	C_LEN = 3'd1,
	C_ALO = 3'd2,
	C_AHI = 3'd3,
	C_DATA = 3'd4,
	C_SKIP = 3'd5,
	C_DONE = 3'd6;
reg  [2:0] cst = C_TYPE;
reg  [7:0]  rtype = 8'd0;
reg  [8:0]  count = 9'd0;          // bytes left in the record
reg  [15:0] waddr = 16'd0;         // next address to write
reg  [15:0] entry = 16'd0;
reg         entry_ok = 1'b0;

// BAS
localparam [2:0] B_FF = 3'd0,
	B_P0 = 3'd1,
	B_P1 = 3'd2,
	B_N0 = 3'd3,
	B_N1 = 3'd4,
	B_TEXT = 3'd5,
	B_DONE = 3'd6;
reg  [2:0] bst = B_FF;
reg  [15:0] line_start = 16'd0;    // where the current line's pointer goes
reg  [15:0] memsiz = 16'd0;
reg  [7:0]  ptr_lo = 8'd0;
reg  [15:0] patch = 16'd0;         // value for the pointer being written
reg         full = 1'b0;

reg         is_bas = 1'b0, active = 1'b0;
reg  [7:0]  inbyte = 8'd0, rdata = 8'd0;
reg         dl_d = 1'b0, erase_d = 1'b0, m1_d = 1'b1;
reg  [15:0] min_a = 16'hFFFF, max_a = 16'h0000;

wire for_me = (ioctl_index[5:0] == INDEX);

assign ioctl_wait     = (state != S_IDLE);
assign dbg_min_addr   = min_a;
assign dbg_max_addr   = max_a;
assign iterations     = 32'd0;

// start a memory write, come back to state r
task mem_write(input [15:0] a, input [7:0] d, input [5:0] r);
	loader_addr <= a; loader_data <= d; loader_wr <= 1'b1; ret <= r; state <= S_WR;
endtask
task mem_read(input [15:0] a, input [5:0] r);
	loader_addr <= a; loader_wr <= 1'b0; ret <= r; state <= S_RD;
endtask

always @(posedge clock) begin
	dl_d    <= ioctl_download;
	erase_d <= erase_mem;
	m1_d    <= cpum1;

	if (reset) begin
		state <= S_IDLE; cst <= C_TYPE; bst <= B_FF;
		loader_wr <= 1'b0; loader_download <= 1'b0; execute_enable <= 1'b0;
		active <= 1'b0; entry_ok <= 1'b0; full <= 1'b0;
		loader_addr <= 16'd0; loader_data <= 8'd0;
	end else begin
		case (state)
		// ---------------------------------------------------------------- idle
		S_IDLE: begin
			execute_enable <= 1'b0;
			if (erase_mem && !erase_d && !active) begin
				loader_download <= 1'b1; waddr <= 16'h4000; state <= S_ERASE;
			end else if (ioctl_download && for_me && ioctl_wr) begin
				inbyte <= ioctl_dout;
				if (!active || ioctl_addr == 24'd0) begin
					// first byte of a new file
					active <= 1'b1; loader_download <= 1'b1;
					is_bas <= (ioctl_index[7:6] == 2'd1);
					cst <= C_TYPE; bst <= B_FF; entry_ok <= 1'b0; full <= 1'b0;
					min_a <= 16'hFFFF; max_a <= 16'h0000;
					state <= (ioctl_index[7:6] == 2'd1) ? S_BAS_RD0 : S_CMD;
				end else
					state <= is_bas ? S_BAS : S_CMD;
			end else if (active && dl_d && !ioctl_download) begin
				state <= S_FINISH;          // file has ended
			end
		end

		// ------------------------------------------------- memory access helper
		S_WR:  begin loader_wr <= 1'b0; state <= S_WR1; end
		S_WR1: state <= S_WR2;               // stall is visible from here on
		S_WR2: if (!mem_stall) state <= ret;
		S_RD:  state <= S_RD1;
		S_RD1: state <= S_RD2;
		S_RD2: if (!mem_stall) begin rdata <= loader_din; state <= ret; end

		// ----------------------------------------------------------------- CMD
		S_CMD: begin
			state <= S_IDLE;
			case (cst)
			C_TYPE: begin rtype <= inbyte; cst <= C_LEN; end
			C_LEN: begin
				case (rtype)
				8'h01: begin count <= (inbyte < 8'd3) ? {1'b1, inbyte} : {1'b0, inbyte}; cst <= C_ALO; end
				8'h02: begin count <= {1'b0, inbyte}; cst <= C_ALO; end
				8'h03: cst <= C_DONE;
				default: if (inbyte == 8'd0) cst <= C_TYPE; else begin count <= {1'b0, inbyte}; cst <= C_SKIP; end
				endcase
			end
			C_ALO: begin
				if (rtype == 8'h02) entry[7:0] <= inbyte; else waddr[7:0] <= inbyte;
				count <= count - 9'd1;
				if (count == 9'd1) cst <= (rtype == 8'h02) ? C_DONE : C_TYPE;   // short record
				else cst <= C_AHI;
			end
			C_AHI: begin
				count <= count - 9'd1;
				if (rtype == 8'h02) begin
					entry[15:8] <= inbyte; entry_ok <= 1'b1;
					cst <= (count == 9'd1) ? C_DONE : C_SKIP;
				end else begin
					waddr[15:8] <= inbyte;
					cst <= (count == 9'd1) ? C_TYPE : C_DATA;
				end
			end
			C_DATA: begin
				if (waddr < min_a) min_a <= waddr;
				if (waddr > max_a) max_a <= waddr;
				count <= count - 9'd1;
				cst   <= (count == 9'd1) ? C_TYPE : C_DATA;
				waddr <= waddr + 16'd1;
				mem_write(waddr, inbyte, S_IDLE);
			end
			C_SKIP: begin
				count <= count - 9'd1;
				if (count == 9'd1) cst <= (rtype == 8'h02) ? C_DONE : C_TYPE;
			end
			C_DONE: ;                         // ignore anything after the end
			default: cst <= C_DONE;
			endcase
		end

		// ----------------------------------------------------------------- BAS
		// read TXTTAB and MEMSIZ before taking the first byte (0xFF)
		S_BAS_RD0: mem_read(TXTTAB, S_BAS_RD1);
		S_BAS_RD1: begin line_start[7:0] <= rdata; mem_read(TXTTAB + 16'd1, S_BAS_RD2); end
		S_BAS_RD2: begin line_start[15:8] <= rdata; mem_read(MEMSIZ, S_BAS_RD3); end
		S_BAS_RD3: begin memsiz[7:0] <= rdata; mem_read(MEMSIZ + 16'd1, S_BAS_RD4); end
		S_BAS_RD4: begin
			memsiz[15:8] <= rdata;
			waddr <= line_start;
			min_a <= line_start;
			state <= S_BAS;
		end

		S_BAS: begin
			state <= S_IDLE;
			case (bst)
			B_FF: if (inbyte == 8'hFF) bst <= B_P0; else bst <= B_DONE;   // not a tokenised file
			B_P0: begin ptr_lo <= inbyte; bst <= B_P1; end
			B_P1: begin
				if (ptr_lo == 8'h00 && inbyte == 8'h00) begin
					bst <= B_DONE; state <= S_BAS_END1;          // end of program
				end else begin
					line_start <= waddr;                         // pointer written when the line ends
					waddr <= waddr + 16'd2;
					bst <= B_N0;
				end
			end
			B_N0, B_N1, B_TEXT: begin
				if (full) ;
				else if (waddr + 16'd2 > memsiz) begin
					// no room for this byte plus an end marker: drop the unfinished line
					full <= 1'b1; waddr <= line_start; bst <= B_DONE; state <= S_BAS_END1;
				end else begin
					if (waddr > max_a) max_a <= waddr;
					waddr <= waddr + 16'd1;
					if (bst == B_N0) bst <= B_N1;
					else if (bst == B_N1) bst <= B_TEXT;
					else if (inbyte == 8'h00) bst <= B_P0;
					if (bst == B_TEXT && inbyte == 8'h00) begin
						patch <= waddr + 16'd1;                  // next line starts here
						mem_write(waddr, inbyte, S_BAS_PTR1);
					end else
						mem_write(waddr, inbyte, S_IDLE);
				end
			end
			B_DONE: ;
			default: bst <= B_DONE;
			endcase
		end
		S_BAS_PTR1: mem_write(line_start,         patch[7:0],  S_BAS_PTR2);
		S_BAS_PTR2: begin waddr <= patch; mem_write(line_start + 16'd1, patch[15:8], S_IDLE); end

		// end marker at waddr, then the three end pointers = waddr + 2
		S_BAS_END1: begin patch <= waddr + 16'd2; mem_write(waddr, 8'h00, S_BAS_END2); end
		S_BAS_END2: mem_write(waddr + 16'd1,  8'h00,       S_BAS_END3);
		S_BAS_END3: mem_write(VARTAB,         patch[7:0],  S_BAS_END4);
		S_BAS_END4: mem_write(VARTAB + 16'd1, patch[15:8], S_BAS_END5);
		S_BAS_END5: mem_write(ARYTAB,         patch[7:0],  S_BAS_END6);
		S_BAS_END6: mem_write(ARYTAB + 16'd1, patch[15:8], S_BAS_END7);
		S_BAS_END7: mem_write(STREND,         patch[7:0],  S_BAS_DONE);
		S_BAS_DONE: begin
			if (patch - 16'd1 > max_a) max_a <= patch - 16'd1;
			mem_write(STREND + 16'd1, patch[15:8], S_IDLE);
		end

		// ---------------------------------------------------------- end of file
		S_FINISH: begin
			active <= 1'b0;
			if (is_bas) begin
				if (bst != B_DONE && bst != B_FF) begin
					// file ended without the 00 00 marker: close the program after
					// the last whole line
					bst <= B_DONE;
					if (bst != B_P0) waddr <= line_start;
					loader_download <= 1'b1; state <= S_BAS_END1; active <= 1'b1;
				end else begin
					loader_download <= 1'b0; state <= S_IDLE;
				end
			end else begin
				loader_download <= 1'b0;
				execute_addr    <= entry;
				state <= (entry_ok && execute_method < 2'd2) ? S_EXEC_WAIT : S_IDLE;
			end
		end
		// start the program: one clock after the CPU begins an M1 cycle
		S_EXEC_WAIT: if (m1_d && !cpum1) begin execute_enable <= 1'b1; state <= S_IDLE; end  // one clock, cleared in S_IDLE

		// --------------------------------------------------------------- erase
		S_ERASE:  mem_write(waddr, 8'h00, S_ERASE1);
		S_ERASE1: begin
			if (waddr == 16'hFFFF) begin loader_download <= 1'b0; state <= S_IDLE; end
			else begin waddr <= waddr + 16'd1; state <= S_ERASE; end
		end

		default: state <= S_IDLE;
		endcase
	end
end

endmodule
