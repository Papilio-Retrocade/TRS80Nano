//
// sdram16.v - two-port byte-wide front end for a 16 bit SDR SDRAM (W9825G6)
//
// Written for the TRS80Nano Retrocade port (GPL-3.0-or-later).
//
// Both ports behave like a RAM with a registered read that is *continuously
// refreshed*: whenever x_addr changes, the controller fetches the new byte;
// x_stall stays high until x_dout belongs to x_addr (and any write for
// (x_addr,x_din) has been committed).  The CPU is simply not clocked while
// b_stall is high, so the slow SDRAM looks like single-cycle memory.
//
// Port A writes are *pulse* triggered (one clock is enough): the request is latched
// and committed later.  Port B writes are level based (the CPU holds them).
//
// Byte address bits [16:1] select the 16 bit word, bit 0 the byte lane.
// One bank, row = word[15:9], column = word[8:0]. 128 KB used.
//
// SDRAM clock is the inverted system clock (done in the top), command
// timing is for ~42 MHz: tRCD 1 clk, CL2, auto precharge, burst length 1.
//
module sdram16 (
	input  wire        clk,
	input  wire        rst_n,        // low = init sequence restarts
	output reg         ready,        // init done

	// SDRAM pins
	output reg  [12:0] sd_addr,
	output reg  [1:0]  sd_ba,
	output reg  [1:0]  sd_dqm,
	inout  wire [15:0] sd_dq,
	output wire        sd_cs_n,
	output wire        sd_ras_n,
	output wire        sd_cas_n,
	output wire        sd_we_n,

	// port A (loader, cassette read-back)
	input  wire [16:0] a_addr,
	input  wire        a_we,
	input  wire [7:0]  a_din,
	output reg  [7:0]  a_dout,
	output wire        a_stall,

	// port B (CPU)
	input  wire [16:0] b_addr,
	input  wire        b_we,
	input  wire [7:0]  b_din,
	output reg  [7:0]  b_dout,
	output wire        b_stall
);

localparam [3:0] CMD_NOP = 4'b0111, CMD_ACT = 4'b0011, CMD_RD = 4'b0101,
                 CMD_WR  = 4'b0100, CMD_PRE = 4'b0010, CMD_REF = 4'b0001,
                 CMD_MRS = 4'b0000;

reg [3:0] cmd;
assign {sd_cs_n, sd_ras_n, sd_cas_n, sd_we_n} = cmd;

reg [15:0] dq_out;
reg        dq_oe;
assign sd_dq = dq_oe ? dq_out : 16'hzzzz;

// ------------------------------------------------------------------
// per-port cache state
// ------------------------------------------------------------------
reg [16:0] a_rd_addr, b_rd_addr;
reg        a_rd_valid, b_rd_valid;
reg        b_wv;                       // last committed port B write info valid
reg [16:0] b_waddr;
reg [7:0]  b_wdata;
reg        a_pend, a_we_d;             // port A latched write request
reg [16:0] a_paddr, a_acc_addr;
reg [7:0]  a_pdata, a_acc_data;

wire a_need_wr = a_pend;
wire b_need_wr = b_we && !(b_wv && b_waddr == b_addr && b_wdata == b_din);
wire a_need_rd = !a_pend && !(a_rd_valid && a_rd_addr == a_addr);
wire b_need_rd = !b_need_wr && !(b_rd_valid && b_rd_addr == b_addr);

assign a_stall = !ready || a_pend || a_need_rd;
// port B is the CPU: it samples the stall only at its clock-enable pulse (8+ clocks apart at
// 1x..3x), so the stall can be registered to keep the address compare out of the CPU enable path.
reg b_stall_r = 1'b1;
always @(posedge clk) b_stall_r <= !ready || b_need_wr || b_need_rd;
assign b_stall = b_stall_r;

// ------------------------------------------------------------------
// main state machine
// ------------------------------------------------------------------
localparam [3:0] S_RESET = 0, S_WAIT = 1, S_INIT = 2, S_IDLE = 3, S_OP = 4, S_REF = 5;

reg [3:0]  state;
reg [15:0] cnt;
reg [4:0]  step;
reg [9:0]  refcnt;
reg        refresh_due;

// the operation in flight
reg        op_port;      // 0 = A, 1 = B
reg        op_write;
reg [16:0] op_addr;
reg [7:0]  op_din;

wire [15:0] op_word = op_addr[16:1];

always @(posedge clk) begin
	cmd     <= CMD_NOP;
	dq_oe   <= 1'b0;
	sd_dqm  <= 2'b00;
	sd_ba   <= 2'b00;

	// refresh timer (every ~7 us)
	if (refcnt == 10'd290) begin refcnt <= 0; refresh_due <= 1'b1; end
	else refcnt <= refcnt + 10'd1;

	if (!rst_n) begin
		state <= S_RESET; ready <= 1'b0; cnt <= 0; step <= 0;
		a_rd_valid <= 0; b_rd_valid <= 0; a_pend <= 0; a_we_d <= 0; b_wv <= 0;
		refresh_due <= 1'b0; refcnt <= 0;
		a_dout <= 8'h00; b_dout <= 8'h00;
	end else begin
		// port B forgets its last write when it stops writing
		if (!b_we) b_wv <= 1'b0;
		// port A: latch a new write (a held request is only taken once)
		a_we_d <= a_we;
		if (a_we && !a_pend && !(a_we_d && a_acc_addr == a_addr && a_acc_data == a_din)) begin
			a_pend <= 1'b1; a_paddr <= a_addr; a_pdata <= a_din;
			a_acc_addr <= a_addr; a_acc_data <= a_din;
		end

		case (state)
		S_RESET: begin cnt <= 16'd4400; state <= S_WAIT; end   // > 100 us
		S_WAIT: begin
			if (cnt == 0) begin state <= S_INIT; step <= 0; end
			else cnt <= cnt - 16'd1;
		end
		S_INIT: begin
			step <= step + 5'd1;
			case (step)
			5'd0: begin cmd <= CMD_PRE; sd_addr <= 13'b0010000000000; end   // precharge all
			5'd3: begin cmd <= CMD_REF; end
			5'd8: begin cmd <= CMD_REF; end
			5'd13: begin cmd <= CMD_MRS; sd_addr <= 13'b0001000100000; end  // CL2, BL1, single write
			5'd16: begin state <= S_IDLE; ready <= 1'b1; refresh_due <= 1'b0; end
			default: ;
			endcase
		end
		S_IDLE: begin
			step <= 0;
			if (refresh_due) begin
				cmd <= CMD_REF; refresh_due <= 1'b0; state <= S_REF;
			end else if (b_need_wr) begin
				op_port <= 1; op_write <= 1; op_addr <= b_addr; op_din <= b_din; state <= S_OP;
			end else if (a_need_wr) begin
				op_port <= 0; op_write <= 1; op_addr <= a_paddr; op_din <= a_pdata; state <= S_OP;
			end else if (b_need_rd) begin
				op_port <= 1; op_write <= 0; op_addr <= b_addr; state <= S_OP;
			end else if (a_need_rd) begin
				op_port <= 0; op_write <= 0; op_addr <= a_addr; state <= S_OP;
			end
		end
		S_REF: begin
			step <= step + 5'd1;
			if (step == 4'd3) state <= S_IDLE;     // tRFC ~ 4 clocks
		end
		S_OP: begin
			step <= step + 5'd1;
			case (step)
			4'd0: begin cmd <= CMD_ACT; sd_addr <= {4'b0000, op_word[15:9], 2'b00}; end
			4'd2: begin
				sd_addr <= {2'b00, 1'b1, 1'b0, op_word[8:0]};      // A10 = auto precharge
				if (op_write) begin
					cmd <= CMD_WR; dq_oe <= 1'b1; dq_out <= {op_din, op_din};
					sd_dqm <= op_addr[0] ? 2'b01 : 2'b10;          // keep the other lane
				end else cmd <= CMD_RD;
			end
			4'd3: if (op_write) begin dq_oe <= 1'b0; end
			4'd5: begin
				if (!op_write) begin
					// word sampled now; pick the lane
					if (op_port) begin b_dout <= op_addr[0] ? sd_dq[15:8] : sd_dq[7:0]; b_rd_addr <= op_addr; b_rd_valid <= 1'b1; end
					else         begin a_dout <= op_addr[0] ? sd_dq[15:8] : sd_dq[7:0]; a_rd_addr <= op_addr; a_rd_valid <= 1'b1; end
				end else begin
					if (op_port) begin b_wv <= 1'b1; b_waddr <= op_addr; b_wdata <= op_din;
					                   b_rd_addr <= op_addr; b_rd_valid <= 1'b1; b_dout <= op_din; end
					else         begin a_pend <= 1'b0;
					                   a_rd_addr <= op_addr; a_rd_valid <= 1'b1; a_dout <= op_din; end
					// write-through into either port's cached byte
					if (a_rd_valid && a_rd_addr == op_addr) a_dout <= op_din;
					if (b_rd_valid && b_rd_addr == op_addr) b_dout <= op_din;
				end
			end
			4'd6: state <= S_IDLE;                                  // let tRP / tDAL finish
			default: ;
			endcase
		end
		default: state <= S_RESET;
		endcase
	end
end

endmodule
