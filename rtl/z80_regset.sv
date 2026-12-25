//
// z80_regset.sv - start a loaded program by loading the T80 register set
//
// Copyright (c) 2026 Papilio Labs (TRS80Nano Retrocade port)
//
// This program is free software: you can redistribute it and/or modify it
// under the terms of the GNU General Public License as published by the Free
// Software Foundation, either version 3 of the License, or (at your option)
// any later version. See LICENSE.
//
// Written new for TRS80Nano from the T80 DIR port layout (rtl/T80/T80.vhd).
// It replaces an earlier module of the same name that had a non-commercial
// licence; no code was taken from it.
//
// T80 DIR layout, low bit first: A[7:0] F[15:8] A'[23:16] F'[31:24] I[39:32]
// R[47:40] SP[63:48] PC[79:64] BC DE HL IX BC' DE' HL' IY [207:80]
// IM[209:208] IFF1[210] IFF2[211].
//
// execute_method (OSD "CMD run"):
//   0 = CAS  : PC = execute_addr, SP = SP_ADDR (0x4200, as after a cassette load)
//   1 = JMP  : PC = execute_addr, SP kept
//   2 = None : no register load (the program is only placed in memory)
// All other registers are cleared, interrupts stay disabled, IM 0.
//

module z80_regset
#( parameter
	SP_ADDR = 16'h4200
)
(
	input  wire [15:0]   execute_addr,
	input  wire          execute_enable,
	input  wire [1:0]    execute_method,
	input  wire [15:0]   REG_SP_ADDR,     // current stack pointer of the CPU

	output logic [211:0] dir_out,
	output logic         dir_set
);

wire [15:0] new_sp = (execute_method == 2'd0) ? SP_ADDR : REG_SP_ADDR;

always_comb begin
	dir_out        = 212'd0;
	dir_out[63:48] = new_sp;
	dir_out[79:64] = execute_addr;
	dir_set        = execute_enable && (execute_method < 2'd2);
end

endmodule
