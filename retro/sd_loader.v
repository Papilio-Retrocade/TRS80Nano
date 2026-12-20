//
// sd_loader.v - copies a file from the SD card (through FPGA-Companion's sd_card
// interface) into the core's memory as an "ioctl" byte stream.
//
//   source 0  cassette  (.cas)  -> ioctl_index 1   (cassette area, bit 16)
//   source 1  program   (.cmd/.bas) -> ioctl_index 2 (CMD) or 66 (BAS, first byte 0xFF)
//   source 2  ROM       (.rom)  -> ioctl_index 0   (0x0000-0x37FF, CPU held in reset)
//
// Bytes are issued one per PACE clocks and only while ioctl_wait is low.
//
module sd_loader #(
	parameter PACE = 6'd48
) (
	input  wire        clk,
	input  wire        reset,

	output reg  [31:0] sd_lba,
	output reg  [2:0]  sd_rd,            // one request line per source
	input  wire        sd_busy,          // already qualified with "for the loader"
	input  wire        sd_done,
	input  wire [8:0]  sd_byte_index,
	input  wire [7:0]  sd_rd_data,
	input  wire        sd_rd_byte_strobe,

	input  wire [2:0]  img_mounted,
	input  wire [31:0] img_size,

	output reg         ioctl_download,
	output reg  [15:0] ioctl_index,
	output reg  [15:0] ioctl_addr,
	output reg  [7:0]  ioctl_data,
	output reg         ioctl_wr,
	input  wire        ioctl_wait,

	output wire        busy,
	output reg         rom_loaded        // set once a ROM image has been copied in
);

localparam [3:0] S_IDLE = 0, S_ISSUE = 1, S_WBUSY = 2, S_WDONE = 3, S_START = 4,
                 S_BYTE = 5, S_NEXT = 6, S_END = 7, S_HOLD = 8, S_PRE = 9;

reg [3:0]  state = S_IDLE;
reg [2:0]  mounted_d = 3'b000;
reg [2:0]  pending = 3'b000;
reg [31:0] size0, size1, size2;
reg [1:0]  src;
reg [31:0] size;
reg [31:0] limit;
reg [31:0] pos;           // bytes copied so far
reg [8:0]  idx;
reg [5:0]  pace;
reg [7:0]  hold;
reg        first;

reg [7:0] buffer [0:511];
reg [7:0] buf_q;

assign busy = (state != S_IDLE) || (|pending);

always @(posedge clk) begin
	// sector buffer
	if (sd_rd_byte_strobe && sd_busy) buffer[sd_byte_index] <= sd_rd_data;
	buf_q <= buffer[idx];

	// mount detection (a new image arrives with its size)
	mounted_d <= img_mounted;
	if (img_mounted[0] && !mounted_d[0]) begin if (|img_size) begin pending[0] <= 1'b1; size0 <= img_size; end end
	if (img_mounted[1] && !mounted_d[1]) begin if (|img_size) begin pending[1] <= 1'b1; size1 <= img_size; end end
	if (img_mounted[2] && !mounted_d[2]) begin if (|img_size) begin pending[2] <= 1'b1; size2 <= img_size; end end

	ioctl_wr <= 1'b0;
	if (sd_busy) sd_rd <= 3'b000;

	if (reset) begin
		state <= S_IDLE; sd_rd <= 3'b000; ioctl_download <= 1'b0; ioctl_addr <= 16'd0;
		ioctl_index <= 16'd0; rom_loaded <= 1'b0; pending <= 3'b000;
	end else begin
		case (state)
		S_IDLE: begin
			if (pending[2])      begin pending[2] <= 1'b0; src <= 2'd2; size <= size2; limit <= 32'h3800; state <= S_ISSUE; end
			else if (pending[0]) begin pending[0] <= 1'b0; src <= 2'd0; size <= size0; limit <= 32'h10000; state <= S_ISSUE; end
			else if (pending[1]) begin pending[1] <= 1'b0; src <= 2'd1; size <= size1; limit <= 32'h10000; state <= S_ISSUE; end
			sd_lba <= 32'd0; pos <= 32'd0; first <= 1'b1;
		end
		S_ISSUE: begin
			sd_rd <= (3'b001 << src);
			state <= S_WBUSY;
		end
		S_WBUSY: if (sd_busy) state <= S_WDONE;
		S_WDONE: if (sd_done) begin idx <= 9'd0; pace <= 6'd0; state <= S_PRE; end
		S_PRE: state <= S_START;      // buf_q catches up with idx
		S_START: begin
			// buf_q needs a clock after idx changes; first sector decides the index
			if (first) begin
				first <= 1'b0;
				ioctl_index <= (src == 2'd0) ? 16'd1 : (src == 2'd2) ? 16'd0 :
				               (buf_q == 8'hff) ? 16'd66 : 16'd2;
				ioctl_download <= 1'b1;
				ioctl_addr <= 16'd0;
			end
			state <= S_BYTE;
		end
		S_BYTE: begin
			pace <= pace + 6'd1;
			if (pace >= PACE && !ioctl_wait) begin
				pace <= 6'd0;
				ioctl_data <= buf_q;
				ioctl_addr <= pos[15:0];
				ioctl_wr <= 1'b1;
				pos <= pos + 32'd1;
				idx <= idx + 9'd1;
				state <= S_NEXT;
			end
		end
		S_NEXT: begin
			// buf_q for the next index is ready one clock after idx changes
			if (pos >= size || pos >= limit) begin hold <= 8'd255; state <= S_HOLD; end
			else if (idx == 9'd0) begin sd_lba <= sd_lba + 32'd1; state <= S_ISSUE; end   // 512 bytes done
			else state <= S_BYTE;
		end
		S_HOLD: begin                       // let the consumer finish the last bytes
			if (hold != 0 && !ioctl_wait) hold <= hold - 8'd1;
			else if (hold == 0) state <= S_END;
		end
		S_END: begin
			ioctl_download <= 1'b0;
			if (ioctl_index == 16'd0) rom_loaded <= 1'b1;
			state <= S_IDLE;
		end
		default: state <= S_IDLE;
		endcase
	end
end

endmodule
