//
// keyboard.sv - PS/2 set 2 key events to the TRS-80 Model I keyboard matrix
//
// Copyright (c) 2026 Papilio Labs (TRS80Nano Retrocade port)
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See LICENSE.
//
// Written new for TRS80Nano from the Model I keyboard matrix and the PS/2
// scan code set 2. It replaces an earlier module of the same name that had a
// non-commercial licence; no code was taken from it. The port list is kept.
//
// Input  ps2_key: [10] toggles on every event, [9] pressed, [8] extended (E0),
//        [7:0] scan code (retro/kbd_map.v makes these from USB key codes).
// Output key_data: the CPU reads 0x3800-0x3BFF; each address bit A0-A7 that is
//        1 selects one matrix row, the selected rows are ORed, 1 = pressed.
//
//   row 0 (A0): @ A B C D E F G        row 4 (A4): 0 1 2 3 4 5 6 7
//   row 1 (A1): H I J K L M N O        row 5 (A5): 8 9 : ; , - . /
//   row 2 (A2): P Q R S T U V W        row 6 (A6): ENTER CLEAR BREAK UP DOWN LEFT RIGHT SPACE
//   row 3 (A3): X Y Z                  row 7 (A7): SHIFT
//
// kblayout 0 (TRS-80): keys by position; the PC Shift key is the TRS-80 SHIFT.
//    - = [ give : - @ (the keys right of 0 and right of P on the Model I).
// kblayout 1 (PC): keys by the symbol printed on a US PC keyboard; SHIFT is
//    added or removed for that key, e.g. Shift+2 gives @, Shift+; gives :,
//    = gives SHIFT+- and ' gives SHIFT+7.
// In both: Esc and Pause = BREAK, Tab, F1 and Home = CLEAR, Backspace = LEFT,
//    arrows = arrows, Ctrl = SHIFT+DOWN, the keypad gives digits and + - * . .
//

module keyboard
(
	input             reset,
	input             clk_sys,
	input      [10:0] ps2_key,
	input       [7:0] addr,
	output      [7:0] key_data,
	input             kblayout
);

// map result: {valid, force[1:0], row[2:0], col[2:0]}; force 0 = keep shift,
// 1 = shift off, 2 = shift on
localparam F_KEEP = 2'd0, F_OFF = 2'd1, F_ON = 2'd2;

function automatic [8:0] k(input [2:0] r, input [2:0] c, input [1:0] f);
	k = {1'b1, f, r, c};
endfunction

function automatic [8:0] map(input [7:0] sc, input sh, input pc);
	map = 9'd0;
	case (sc)
	// letters
	8'h1C: map = k(0,1,F_KEEP); 8'h32: map = k(0,2,F_KEEP); 8'h21: map = k(0,3,F_KEEP); 8'h23: map = k(0,4,F_KEEP);
	8'h24: map = k(0,5,F_KEEP); 8'h2B: map = k(0,6,F_KEEP); 8'h34: map = k(0,7,F_KEEP);
	8'h33: map = k(1,0,F_KEEP); 8'h43: map = k(1,1,F_KEEP); 8'h3B: map = k(1,2,F_KEEP); 8'h42: map = k(1,3,F_KEEP);
	8'h4B: map = k(1,4,F_KEEP); 8'h3A: map = k(1,5,F_KEEP); 8'h31: map = k(1,6,F_KEEP); 8'h44: map = k(1,7,F_KEEP);
	8'h4D: map = k(2,0,F_KEEP); 8'h15: map = k(2,1,F_KEEP); 8'h2D: map = k(2,2,F_KEEP); 8'h1B: map = k(2,3,F_KEEP);
	8'h2C: map = k(2,4,F_KEEP); 8'h3C: map = k(2,5,F_KEEP); 8'h2A: map = k(2,6,F_KEEP); 8'h1D: map = k(2,7,F_KEEP);
	8'h22: map = k(3,0,F_KEEP); 8'h35: map = k(3,1,F_KEEP); 8'h1A: map = k(3,2,F_KEEP);

	// digit row
	8'h45: map = !pc ? k(4,0,F_KEEP) : sh ? k(5,1,F_ON)  : k(4,0,F_OFF);   // 0  )
	8'h16: map = !pc ? k(4,1,F_KEEP) : sh ? k(4,1,F_ON)  : k(4,1,F_OFF);   // 1  !
	8'h1E: map = !pc ? k(4,2,F_KEEP) : sh ? k(0,0,F_OFF) : k(4,2,F_OFF);   // 2  @
	8'h26: map = !pc ? k(4,3,F_KEEP) : sh ? k(4,3,F_ON)  : k(4,3,F_OFF);   // 3  #
	8'h25: map = !pc ? k(4,4,F_KEEP) : sh ? k(4,4,F_ON)  : k(4,4,F_OFF);   // 4  $
	8'h2E: map = !pc ? k(4,5,F_KEEP) : sh ? k(4,5,F_ON)  : k(4,5,F_OFF);   // 5  %
	8'h36: map = !pc ? k(4,6,F_KEEP) : sh ? k(6,3,F_OFF) : k(4,6,F_OFF);   // 6  ^ = up arrow
	8'h3D: map = !pc ? k(4,7,F_KEEP) : sh ? k(4,6,F_ON)  : k(4,7,F_OFF);   // 7  &
	8'h3E: map = !pc ? k(5,0,F_KEEP) : sh ? k(5,2,F_ON)  : k(5,0,F_OFF);   // 8  *
	8'h46: map = !pc ? k(5,1,F_KEEP) : sh ? k(5,0,F_ON)  : k(5,1,F_OFF);   // 9  (
	8'h4E: map = !pc ? k(5,2,F_KEEP) : sh ? 9'd0         : k(5,5,F_OFF);   // -  _
	8'h55: map = !pc ? k(5,5,F_KEEP) : sh ? k(5,3,F_ON)  : k(5,5,F_ON);    // =  +

	// punctuation
	8'h54: map = !pc ? k(0,0,F_KEEP) : 9'd0;                                // [  -> @ (TRS-80 layout)
	8'h0E: map = !pc ? k(0,0,F_KEEP) : 9'd0;                                // `  -> @ (TRS-80 layout)
	8'h4C: map = !pc ? k(5,3,F_KEEP) : sh ? k(5,2,F_OFF) : k(5,3,F_OFF);   // ;  :
	8'h52: map = !pc ? 9'd0          : sh ? k(4,2,F_ON)  : k(4,7,F_ON);    // '  "
	8'h41: map = !pc ? k(5,4,F_KEEP) : sh ? k(5,4,F_ON)  : k(5,4,F_OFF);   // ,  <
	8'h49: map = !pc ? k(5,6,F_KEEP) : sh ? k(5,6,F_ON)  : k(5,6,F_OFF);   // .  >
	8'h4A: map = !pc ? k(5,7,F_KEEP) : sh ? k(5,7,F_ON)  : k(5,7,F_OFF);   // /  ? (also keypad /)

	// control keys
	8'h5A: map = k(6,0,F_KEEP);                       // Enter, keypad Enter
	8'h0D, 8'h05: map = k(6,1,F_KEEP);                // Tab, F1 (and Home from kbd_map) = CLEAR
	8'h76: map = k(6,2,F_KEEP);                       // Esc, Pause = BREAK
	8'h75: map = k(6,3,F_KEEP);                       // up (keypad 8)
	8'h72: map = k(6,4,F_KEEP);                       // down (keypad 2)
	8'h6B, 8'h66: map = k(6,5,F_KEEP);                // left (keypad 4), Backspace
	8'h74: map = k(6,6,F_KEEP);                       // right (keypad 6)
	8'h29: map = k(6,7,F_KEEP);                       // Space
	8'h14: map = k(6,4,F_ON);                         // Ctrl = SHIFT + DOWN

	// keypad
	8'h70: map = k(4,0,F_OFF); 8'h69: map = k(4,1,F_OFF); 8'h7A: map = k(4,3,F_OFF);
	8'h73: map = k(4,5,F_OFF); 8'h6C: map = k(4,7,F_OFF); 8'h7D: map = k(5,1,F_OFF);
	8'h71: map = k(5,6,F_OFF);                        // .
	8'h7C: map = k(5,2,F_ON);                         // *
	8'h7B: map = k(5,5,F_OFF);                        // -
	8'h79: map = k(5,3,F_ON);                         // +
	default: map = 9'd0;
	endcase
endfunction

// extended (E0) codes, for a source that sends them; retro/kbd_map.v does not
function automatic [8:0] map_key(input ext, input [7:0] sc, input sh, input pc);
	if (!ext) map_key = map(sc, sh, pc);
	else case (sc)
	8'h6C: map_key = k(6,1,F_KEEP);                   // Home = CLEAR
	8'h75, 8'h72, 8'h6B, 8'h74, 8'h5A, 8'h4A, 8'h14: map_key = map(sc, sh, pc);
	default: map_key = 9'd0;                          // Ins, Del, End, PgUp/Dn, PrtSc, GUI
	endcase
endfunction

reg  [63:0] mx = 64'd0;                  // matrix, bit = row*8 + column
reg        lshift = 1'b0, rshift = 1'b0;
reg  [1:0] force_sh = F_KEEP;
reg  [8:0] force_key = 9'd0;              // {ext, code} that set force_sh
reg        tgl_d = 1'b0, layout_d = 1'b0;

wire        pressed = ps2_key[9];
wire [7:0]  code    = ps2_key[7:0];
wire        pc      = kblayout;
wire        shifted = lshift | rshift;

wire [8:0] m_now = map_key(ps2_key[8], code, shifted, pc);
wire [8:0] m_sh0 = map_key(ps2_key[8], code, 1'b0,    pc);
wire [8:0] m_sh1 = map_key(ps2_key[8], code, 1'b1,    pc);

always @(posedge clk_sys) begin
	tgl_d    <= ps2_key[10];
	layout_d <= kblayout;
	if (reset || layout_d != kblayout) begin
		mx <= 64'd0;
		lshift <= 1'b0; rshift <= 1'b0; force_sh <= F_KEEP;
	end else if (ps2_key[10] != tgl_d) begin
		if (code == 8'h12 && !ps2_key[8]) lshift <= pressed;
		else if (code == 8'h59)           rshift <= pressed;
		else if (pressed) begin
			if (m_now[8]) begin
				mx[m_now[5:0]] <= 1'b1;
				force_sh  <= m_now[7:6];
				force_key <= ps2_key[8:0];
			end
		end else begin
			// the shift state may have changed since the press: release both mappings
			if (m_sh0[8]) mx[m_sh0[5:0]] <= 1'b0;
			if (m_sh1[8]) mx[m_sh1[5:0]] <= 1'b0;
			if (force_key == ps2_key[8:0]) force_sh <= F_KEEP;
		end
	end
end

wire shift_bit = (force_sh == F_ON) ? 1'b1 : (force_sh == F_OFF) ? 1'b0 : shifted;

wire [7:0] row7 = {7'd0, shift_bit};
assign key_data = (addr[0] ? mx[ 7: 0] : 8'h00) | (addr[1] ? mx[15: 8] : 8'h00) |
                  (addr[2] ? mx[23:16] : 8'h00) | (addr[3] ? mx[31:24] : 8'h00) |
                  (addr[4] ? mx[39:32] : 8'h00) | (addr[5] ? mx[47:40] : 8'h00) |
                  (addr[6] ? mx[55:48] : 8'h00) | (addr[7] ? row7      : 8'h00);

endmodule
