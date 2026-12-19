//
// sysctrl_trs.v - system control interface to FPGA-Companion for the TRS80Nano
//
// Derived from MiSTeryNano's sysctrl.v (core specific parts replaced).
// Reports core ID 0, so Companion reads the menu XML (gzip) from the core
// with command 8 and sends settings with command 4 (id byte, value byte).
//
module sysctrl_trs (
	input             clk,
	input             reset,

	input             data_in_strobe,
	input             data_in_start,
	input      [7:0]  data_in,
	output reg [7:0]  data_out,

	output            int_out_n,
	input      [7:0]  int_in,
	output reg [7:0]  int_ack,

	// values that can be configured by the user
	output reg [1:0]  system_reset,      // 0 run, 1 reset, 2 erase memory + reset
	output reg [1:0]  system_scanlines,
	output reg [1:0]  system_volume,
	output reg [1:0]  system_color,      // 0 white, 1 green, 2 amber
	output reg [1:0]  system_overscan,
	output reg [1:0]  system_speed,      // 0 1x, 1 2x, 2 3x
	output reg        system_layout,     // 0 TRS-80, 1 PC
	output reg [1:0]  system_exec,       // CMD exec method: 0 CAS, 1 JMP, 2 none
	output reg [1:0]  system_joytype,
	output reg        system_testpat,
	output reg        system_protect     // write protect disks
);

reg [3:0] state;
reg [7:0] command;
reg [7:0] id;

reg coldboot = 1'b1;
reg sys_int = 1'b1;

assign int_out_n = (int_in != 8'h00 || sys_int) ? 1'b0 : 1'b1;

// menu: gzip -n trs80.xml ; xxd -c1 -p trs80.xml.gz > trs80_xml.hex
reg [11:0] menu_rom_addr;
reg [7:0]  menu_rom_data;
reg [7:0]  trs80_xml[4096];
initial $readmemh("trs80_xml.hex", trs80_xml);
always @(posedge clk) menu_rom_data <= trs80_xml[menu_rom_addr];

always @(posedge clk) begin
	if (reset) begin
		state <= 4'd0;
		int_ack <= 8'h00;
		coldboot <= 1'b1;
		sys_int <= 1'b1;
		system_reset <= 2'b00;
		system_scanlines <= 2'd0;
		system_volume <= 2'd2;
		system_color <= 2'd0;
		system_overscan <= 2'd0;
		system_speed <= 2'd0;
		system_layout <= 1'b0;
		system_exec <= 2'd0;
		system_joytype <= 2'd0;
		system_testpat <= 1'b0;
		system_protect <= 1'b0;
	end else begin
		int_ack <= 8'h00;
		if (int_ack[0]) sys_int <= 1'b0;

		if (data_in_strobe) begin
			if (data_in_start) begin
				state <= 4'd0;
				command <= data_in;
				menu_rom_addr <= 12'd0;
				data_out <= 8'h00;
			end else begin
				if (state != 4'd15) state <= state + 4'd1;

				// CMD 0: core identification
				if (command == 8'd0) begin
					if (state == 4'd0) data_out <= 8'h5c;
					if (state == 4'd1) data_out <= 8'h42;
					if (state == 4'd2) data_out <= 8'h00;   // core ID 0: menu comes from the core
				end

				// CMD 3: buttons (none on the Retrocade)
				if (command == 8'd3) data_out <= 8'h00;

				// CMD 4: config values
				if (command == 8'd4) begin
					if (state == 4'd0) id <= data_in;
					if (state == 4'd1) begin
						if (id == "R") system_reset     <= data_in[1:0];
						if (id == "S") system_scanlines <= data_in[1:0];
						if (id == "A") system_volume    <= data_in[1:0];
						if (id == "C") system_color     <= data_in[1:0];
						if (id == "W") system_overscan  <= data_in[1:0];
						if (id == "T") system_speed     <= data_in[1:0];
						if (id == "K") system_layout    <= data_in[0];
						if (id == "E") system_exec      <= data_in[1:0];
						if (id == "J") system_joytype   <= data_in[1:0];
						if (id == "Z") system_testpat   <= data_in[0];
						if (id == "P") system_protect   <= data_in[0];
					end
				end

				// CMD 5: interrupt control
				if (command == 8'd5) begin
					if (state == 4'd0) int_ack <= data_in;
					data_out <= { int_in[7:1], sys_int };
				end

				// CMD 6: interrupt source
				if (command == 8'd6) begin
					data_out <= { 7'b0000000, coldboot };
					if (state == 4'd0) coldboot <= 1'b0;
				end

				// CMD 7: port command, no ports implemented
				if (command == 8'd7) data_out <= 8'd0;

				// CMD 8: read (menu) config
				if (command == 8'd8) begin
					data_out <= menu_rom_data;
					menu_rom_addr <= menu_rom_addr + 12'd1;
				end
			end
		end
	end
end

endmodule
