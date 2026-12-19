//
// kbd_map.v - USB HID usage code (as sent by FPGA-Companion for core ID 0)
// to PS/2 set 2 scan code, in the MiSTer ps2_key format used by keyboard.sv
//
//   usb_kbd[7]   = 1: key released     usb_kbd[6:0] = HID usage (0x68..0x6f = modifiers)
//   ps2_key[10]  toggles on every event, [9] = pressed, [8] = extended, [7:0] = scan code
//
// TRS-80 specific: BREAK on Esc/Pause, CLEAR on Home/F1/Tab (keyboard.sv maps
// scan code 0x76 to BREAK and 0x0d to CLEAR).
//
module kbd_map (
	input  wire        clk,
	input  wire [7:0]  usb_kbd,
	input  wire        kbd_strobe,
	output reg  [10:0] ps2_key = 11'd0
);

function [7:0] map(input [6:0] u);
	case (u)
	7'h04: map = 8'h1c; 7'h05: map = 8'h32; 7'h06: map = 8'h21; 7'h07: map = 8'h23; // A B C D
	7'h08: map = 8'h24; 7'h09: map = 8'h2b; 7'h0a: map = 8'h34; 7'h0b: map = 8'h33; // E F G H
	7'h0c: map = 8'h43; 7'h0d: map = 8'h3b; 7'h0e: map = 8'h42; 7'h0f: map = 8'h4b; // I J K L
	7'h10: map = 8'h3a; 7'h11: map = 8'h31; 7'h12: map = 8'h44; 7'h13: map = 8'h4d; // M N O P
	7'h14: map = 8'h15; 7'h15: map = 8'h2d; 7'h16: map = 8'h1b; 7'h17: map = 8'h2c; // Q R S T
	7'h18: map = 8'h3c; 7'h19: map = 8'h2a; 7'h1a: map = 8'h1d; 7'h1b: map = 8'h22; // U V W X
	7'h1c: map = 8'h35; 7'h1d: map = 8'h1a;                                         // Y Z
	7'h1e: map = 8'h16; 7'h1f: map = 8'h1e; 7'h20: map = 8'h26; 7'h21: map = 8'h25; // 1 2 3 4
	7'h22: map = 8'h2e; 7'h23: map = 8'h36; 7'h24: map = 8'h3d; 7'h25: map = 8'h3e; // 5 6 7 8
	7'h26: map = 8'h46; 7'h27: map = 8'h45;                                         // 9 0
	7'h28: map = 8'h5a;   // Enter
	7'h29: map = 8'h76;   // Esc   -> BREAK
	7'h2a: map = 8'h66;   // Backspace -> left arrow
	7'h2b: map = 8'h0d;   // Tab   -> CLEAR
	7'h2c: map = 8'h29;   // Space
	7'h2d: map = 8'h4e; 7'h2e: map = 8'h55; 7'h2f: map = 8'h54; 7'h30: map = 8'h5b; // - = [ ]
	7'h31: map = 8'h5d; 7'h33: map = 8'h4c; 7'h34: map = 8'h52; 7'h35: map = 8'h0e; // \ ; ' `
	7'h36: map = 8'h41; 7'h37: map = 8'h49; 7'h38: map = 8'h4a;                     // , . /
	7'h3a: map = 8'h0d;   // F1    -> CLEAR
	7'h3b: map = 8'h06; 7'h3c: map = 8'h04; 7'h3d: map = 8'h0c; 7'h3e: map = 8'h03; // F2 F3 F4 F5
	7'h3f: map = 8'h0b; 7'h40: map = 8'h83; 7'h41: map = 8'h0a; 7'h42: map = 8'h01; // F6 F7 F8 F9
	7'h43: map = 8'h09; 7'h44: map = 8'h78; 7'h45: map = 8'h07;                     // F10 F11 F12
	7'h48: map = 8'h76;   // Pause -> BREAK
	7'h4a: map = 8'h0d;   // Home  -> CLEAR
	7'h4f: map = 8'h74; 7'h50: map = 8'h6b; 7'h51: map = 8'h72; 7'h52: map = 8'h75; // right left down up
	7'h54: map = 8'h4a; 7'h55: map = 8'h7c; 7'h56: map = 8'h7b; 7'h57: map = 8'h79; // kp / * - +
	7'h58: map = 8'h5a;                                                             // kp enter
	7'h59: map = 8'h69; 7'h5a: map = 8'h72; 7'h5b: map = 8'h7a; 7'h5c: map = 8'h6b; // kp 1 2 3 4
	7'h5d: map = 8'h73; 7'h5e: map = 8'h74; 7'h5f: map = 8'h6c; 7'h60: map = 8'h75; // kp 5 6 7 8
	7'h61: map = 8'h7d; 7'h62: map = 8'h70; 7'h63: map = 8'h71;                     // kp 9 0 .
	7'h68: map = 8'h14;   // left ctrl  -> CTRL (shift + down arrow)
	7'h69: map = 8'h12;   // left shift
	7'h6c: map = 8'h14;   // right ctrl
	7'h6d: map = 8'h59;   // right shift
	default: map = 8'h00;
	endcase
endfunction

wire [7:0] code = map(usb_kbd[6:0]);

// hid.v toggles kbd_strobe for every key event (it is not a pulse): act on each edge
reg strobe_d = 1'b0;
always @(posedge clk) begin
	strobe_d <= kbd_strobe;
	if (kbd_strobe != strobe_d && code != 8'h00)
		ps2_key <= { ~ps2_key[10], ~usb_kbd[7], 1'b0, code };
end

endmodule
