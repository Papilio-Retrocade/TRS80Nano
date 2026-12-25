//
// trs80nano.sv - TRS-80 Model I (HT1080Z core) on the Papilio Retrocade
//
//   Tang Primer 20K (GW2A-18C), 27 MHz clock, ESP32-S3 FPGA-Companion over SPI,
//   16 bit SDRAM (MiSTer module) as main memory, HDMI out, SD card via Companion.
//
//   Memory (byte addresses in the core's 17 bit space):
//     0x0000-0x37FF  Model I ROM (owner supplied, loaded from SD or flash)
//     0x4000-0xFFFF  RAM
//     0x10000-0x1FFFF cassette image buffer
//
// GPL-3.0-or-later, see ../LICENSE and ../LICENSE-NOTES.md
//
module trs80nano (
	input  wire        clk_in,                 // 27 MHz

	// ESP32-S3 FPGA-Companion SPI
	input  wire        pmod_companion_din,
	output wire        pmod_companion_dout,
	input  wire        pmod_companion_ss,
	input  wire        pmod_companion_clk,
	output wire        pmod_companion_intn,

	// HDMI
	output wire        tmds_clk_n, tmds_clk_p,
	output wire [2:0]  tmds_d_n,  tmds_d_p,

	// SD card (owned by Companion)
	output wire        sd_clk,
	inout  wire        sd_cmd,
	inout  wire [3:0]  sd_dat,

	// SDRAM (16 bit, MiSTer module)
	output wire        O_sdram_clk,
	output wire        O_sdram_cs_n,
	output wire        O_sdram_cas_n,
	output wire        O_sdram_ras_n,
	output wire        O_sdram_wen_n,
	inout  wire [15:0] IO_sdram_dq,
	output wire [12:0] O_sdram_addr,
	output wire [1:0]  O_sdram_ba,
	output wire [1:0]  O_sdram_dqm,

	// SPI flash (ROM boot at power-up; released to the ESP32 bootloader afterwards)
	inout  wire        mspi_clk,
	inout  wire        mspi_cs,
	inout  wire        mspi_di,
	input  wire        mspi_do
);

// ------------------------------------------------------------------
// clocks
// ------------------------------------------------------------------
wire clk_sys, clk_pix5, clk_pix, locked;
trs_pll pll (.clk_in(clk_in), .clk_sys(clk_sys), .clk_pix5(clk_pix5), .clk_pix(clk_pix), .locked(locked));

assign O_sdram_clk = ~clk_sys;

// ------------------------------------------------------------------
// Companion link
// ------------------------------------------------------------------
wire        mcu_sys_strobe, mcu_hid_strobe, mcu_osd_strobe, mcu_sdc_strobe, mcu_start;
wire [7:0]  mcu_data_out, sys_data_out, hid_data_out, sdc_data_out;
wire [7:0]  int_ack;
wire        spi_intn, hid_int, sdc_int;
wire        por_n = locked;

mcu_spi mcu_spi_i (
	.clk(clk_sys), .reset(!por_n),
	.spi_io_ss(pmod_companion_ss), .spi_io_clk(pmod_companion_clk),
	.spi_io_din(pmod_companion_din), .spi_io_dout(pmod_companion_dout),
	.mcu_sys_strobe(mcu_sys_strobe), .mcu_hid_strobe(mcu_hid_strobe),
	.mcu_osd_strobe(mcu_osd_strobe), .mcu_sdc_strobe(mcu_sdc_strobe),
	.mcu_start(mcu_start),
	.mcu_sys_din(sys_data_out), .mcu_hid_din(hid_data_out),
	.mcu_osd_din(8'h00), .mcu_sdc_din(sdc_data_out),
	.mcu_dout(mcu_data_out)
);
assign pmod_companion_intn = spi_intn;

wire [1:0] system_reset, system_scanlines, system_volume, system_color, system_overscan;
wire [1:0] system_speed, system_exec, system_joytype;
wire       system_layout, system_testpat, system_protect;

sysctrl_trs sysctrl_i (
	.clk(clk_sys), .reset(!por_n),
	.data_in_strobe(mcu_sys_strobe), .data_in_start(mcu_start), .data_in(mcu_data_out), .data_out(sys_data_out),
	.int_out_n(spi_intn), .int_in({4'b0000, sdc_int, 1'b0, hid_int, 1'b0}), .int_ack(int_ack),
	.system_reset(system_reset), .system_scanlines(system_scanlines), .system_volume(system_volume),
	.system_color(system_color), .system_overscan(system_overscan), .system_speed(system_speed),
	.system_layout(system_layout), .system_exec(system_exec), .system_joytype(system_joytype),
	.system_testpat(system_testpat), .system_protect(system_protect)
);

wire [7:0] usb_kbd, joystick0, joystick1;
wire       kbd_strobe;
hid hid_i (
	.clk(clk_sys), .reset(!por_n),
	.data_in_strobe(mcu_hid_strobe), .data_in_start(mcu_start), .data_in(mcu_data_out), .data_out(hid_data_out),
	.db9_port(6'd0), .irq(hid_int), .iack(int_ack[1]),
	.usb_kbd(usb_kbd), .kbd_strobe(kbd_strobe),
	.joystick0(joystick0), .joystick1(joystick1), .numpad(),
	.mouse_btns(), .mouse_x(), .mouse_y(), .mouse_strobe(),
	.joystick0ax(), .joystick0ay(), .joystick1ax(), .joystick1ay(), .joystick_strobe(),
	.extra_button0(), .extra_button1()
);

wire [10:0] ps2_key;
kbd_map kbd_map_i (.clk(clk_sys), .usb_kbd(usb_kbd), .kbd_strobe(kbd_strobe), .ps2_key(ps2_key));

// ------------------------------------------------------------------
// SD card: disks 0-3 for the FDC, sources 4/5/6 for the loader
// ------------------------------------------------------------------
wire [31:0] fdc_lba;
wire [3:0]  fdc_rd, fdc_wr;   // drive 3 has no image: only bits 2:0 reach the SD card
wire [7:0]  fdc_wr_data, sd_rd_data;
wire [8:0]  sd_byte_index;
wire        sd_rd_byte_strobe, sd_busy, sd_done, sdc_iack;
wire [63:0] sd_img_size;
wire [7:0]  sd_img_mounted;
wire [2:0]  sd_rsrc;
wire [2:0]  ld_rd;
wire [31:0] ld_lba;

assign sdc_iack = int_ack[3];

wire rsrc_ld    = (sd_rsrc >= 3'd3);                       // sources 3..5 belong to the loader
// One owner at a time: a loader request waits while a disk request is pending or a disk
// transfer is running (the loader keeps its request line up until it sees its own busy),
// so the sector number and the source index always belong together.
wire ld_rd_ok   = !(|fdc_rd[2:0]) && !(|fdc_wr[2:0]) && !(sd_busy && !rsrc_ld);
wire [2:0] ld_rd_g = ld_rd_ok ? ld_rd : 3'b000;
wire ld_sel     = (|ld_rd_g) || (sd_busy && rsrc_ld);
wire fdc_busy   = sd_busy && !rsrc_ld;
wire ld_busy    = sd_busy &&  rsrc_ld;
wire ld_done    = sd_done &&  rsrc_ld;

sd_card #(.CLK_DIV(3'd0), .SLOW_MULT(8'd53)) sd_card_i (
	.rstn(por_n), .clk(clk_sys),
	.sdclk(sd_clk), .sdcmd(sd_cmd), .sddat(sd_dat),
	.data_strobe(mcu_sdc_strobe), .data_start(mcu_start), .data_in(mcu_data_out), .data_out(sdc_data_out),
	.irq(sdc_int), .iack(sdc_iack),
	.image_size(sd_img_size), .image_mounted(sd_img_mounted),
	.rstart({2'b00, ld_rd_g, fdc_rd[2:0]}), .wstart({5'b00000, fdc_wr[2:0]}),
	.rsector(ld_sel ? ld_lba : fdc_lba), .rsrc(sd_rsrc),
	.rbusy(sd_busy), .rdone(sd_done),
	.inbyte(fdc_wr_data),
	.outen(sd_rd_byte_strobe), .outaddr(sd_byte_index), .outbyte(sd_rd_data)
);

// loader: SD -> memory
wire        ioctl_download, ioctl_wr, ioctl_wait;
wire [15:0] ioctl_index, ioctl_addr;
wire [7:0]  ioctl_data;
wire        ld_idle_busy, rom_loaded;
wire        sd_ioctl_download, sd_ioctl_wr;
wire [15:0] sd_ioctl_index, sd_ioctl_addr;
wire [7:0]  sd_ioctl_data;

sd_loader sd_loader_i (
	.clk(clk_sys), .reset(!por_n),
	.sd_lba(ld_lba), .sd_rd(ld_rd),
	.sd_busy(ld_busy), .sd_done(ld_done),
	.sd_byte_index(sd_byte_index), .sd_rd_data(sd_rd_data),
	.sd_rd_byte_strobe(sd_rd_byte_strobe && rsrc_ld),
	.img_mounted(sd_img_mounted[5:3]), .img_size(sd_img_size[31:0]),
	.ioctl_download(sd_ioctl_download), .ioctl_index(sd_ioctl_index), .ioctl_addr(sd_ioctl_addr),
	.ioctl_data(sd_ioctl_data), .ioctl_wr(sd_ioctl_wr), .ioctl_wait(ioctl_wait),
	.busy(ld_idle_busy), .rom_loaded(rom_loaded)
);

// loader: flash -> memory, once at power-up (ROM at flash 0x220000).  An SD load always wins:
// it stops the copy, or keeps it from starting, and takes the ioctl bus.
wire        fl_ioctl_download, fl_ioctl_wr, fl_done, flash_rom_ok;
wire [15:0] fl_ioctl_addr;
wire [7:0]  fl_ioctl_data;
wire        sdram_ready;

flash_rom_boot flash_rom_boot_i (
	.clk(clk_sys), .reset(!por_n), .start(sdram_ready), .abort(ld_idle_busy || rom_loaded),
	.mspi_clk(mspi_clk), .mspi_cs(mspi_cs), .mspi_di(mspi_di), .mspi_do(mspi_do),
	.ioctl_download(fl_ioctl_download), .ioctl_addr(fl_ioctl_addr), .ioctl_data(fl_ioctl_data),
	.ioctl_wr(fl_ioctl_wr), .ioctl_wait(ioctl_wait),
	.done(fl_done), .rom_valid(flash_rom_ok)
);

wire fl_sel       = fl_ioctl_download && !sd_ioctl_download;
assign ioctl_download = fl_sel ? 1'b1            : sd_ioctl_download;
assign ioctl_index    = fl_sel ? 16'd0           : sd_ioctl_index;
assign ioctl_addr     = fl_sel ? fl_ioctl_addr   : sd_ioctl_addr;
assign ioctl_data     = fl_sel ? fl_ioctl_data   : sd_ioctl_data;
assign ioctl_wr       = fl_sel ? fl_ioctl_wr     : sd_ioctl_wr;

// ------------------------------------------------------------------
// SDRAM
// ------------------------------------------------------------------
wire [16:0] mem_a_addr, mem_b_addr;
wire        mem_a_we, mem_b_we, mem_a_stall, mem_b_stall;
wire [7:0]  mem_a_din, mem_a_dout, mem_b_din, mem_b_dout;

sdram16 sdram_i (
	.clk(clk_sys), .rst_n(por_n), .ready(sdram_ready),
	.sd_addr(O_sdram_addr), .sd_ba(O_sdram_ba), .sd_dqm(O_sdram_dqm), .sd_dq(IO_sdram_dq),
	.sd_cs_n(O_sdram_cs_n), .sd_ras_n(O_sdram_ras_n), .sd_cas_n(O_sdram_cas_n), .sd_we_n(O_sdram_wen_n),
	.a_addr(mem_a_addr), .a_we(mem_a_we), .a_din(mem_a_din), .a_dout(mem_a_dout), .a_stall(mem_a_stall),
	.b_addr(mem_b_addr), .b_we(mem_b_we), .b_din(mem_b_din), .b_dout(mem_b_dout), .b_stall(mem_b_stall)
);

// ------------------------------------------------------------------
// TRS-80
// ------------------------------------------------------------------
wire rom_download = ioctl_download && (ioctl_index == 16'd0);
wire rom_ok       = rom_loaded || flash_rom_ok;                    // SD ROM or flash ROM
wire core_reset_c = !por_n || !sdram_ready || !rom_ok || rom_download || system_reset[0];
reg  core_reset   = 1'b1;
always @(posedge clk_sys) core_reset <= core_reset_c;   // registered: keeps the SDRAM ready flag out of the CPU paths
wire erase_mem    = system_reset[1];

// loader data path (as in the MiSTer top): CMD/BAS go through cmd_loader, ROM and CAS straight to memory
wire        cpum1;
wire        loader_wr, loader_download, execute_enable, cmd_wait;
wire [15:0] loader_addr, execute_addr, exec_stack, dbg_min, dbg_max;
wire [7:0]  loader_data, trsram_din;

cmd_loader cmd_loader_i (
	.clock(clk_sys), .reset(core_reset),
	.cpum1(cpum1), .erase_mem(erase_mem),
	.ioctl_download(ioctl_download), .ioctl_wr(ioctl_wr), .ioctl_dout(ioctl_data),
	.ioctl_addr(ioctl_addr), .ioctl_index(ioctl_index), .ioctl_wait(cmd_wait),
	.loader_wr(loader_wr), .loader_download(loader_download),
	.loader_addr(loader_addr), .loader_data(loader_data),
	.mem_stall(mem_a_stall), .loader_din(trsram_din),
	.execute_addr(execute_addr), .execute_enable(execute_enable),
	.execute_method(system_exec), .exec_stack(exec_stack),
	.dbg_min_addr(dbg_min), .dbg_max_addr(dbg_max)
);
assign ioctl_wait = cmd_wait || mem_a_stall;

wire        trsram_wr       = loader_download ? loader_wr : ((ioctl_index[7:1] == 7'd0) ? ioctl_wr : 1'b0);
wire        trsram_rd       = loader_download;
wire        trsram_download = loader_download ? 1'b1 : ((ioctl_index == 16'd1) ? ioctl_download : 1'b0);
wire [16:0] trsram_addr     = loader_download ? {1'b0, loader_addr} : {(|ioctl_index[7:0]), ioctl_addr};
wire [7:0]  trsram_data     = loader_download ? loader_data : ioctl_data;

wire        fdc_clk_dummy;
wire [23:0] core_rgb;
wire        core_ce, core_hb, core_vb, core_hs, core_vs;
wire [8:0]  audiomix;

trs80 trs80_i (
	.reset(core_reset), .clk42m(clk_sys), .cpum1_out(cpum1),
	.RGB(core_rgb), .HSYNC(core_hs), .VSYNC(core_vs), .hblank(core_hb), .vblank(core_vb), .ce_pix(core_ce),
	.LED(),
	.audiomix(audiomix),
	.joy0(joystick0), .joy1(joystick1), .joytype(system_joytype),
	.ps2_key(ps2_key),
	.kybdlayout(system_layout),
	.disp_color(system_color),
	.lcasetype(1'b0),
	.overscan(system_overscan),
	.overclock(system_speed),
	.flicker(1'b0),
	.debug(1'b0),

	.dn_clk(clk_sys), .dn_go(trsram_download), .dn_wr(trsram_wr), .dn_rd(trsram_rd),
	.dn_addr(trsram_addr), .dn_data(trsram_data), .dn_din(trsram_din),

	.loader_download(loader_download),
	.execute_addr(execute_addr), .execute_enable(execute_enable), .execute_method(system_exec),
	.exec_stack(exec_stack),
	.debug_select_line(1'b0), .dbg_max_addr(dbg_max), .dbg_min_addr(dbg_min),

	.img_mounted({1'b0, sd_img_mounted[2:0]}), .img_readonly({4{system_protect}}), .img_size(sd_img_size[31:0]),
	.sd_lba(fdc_lba), .sd_rd(fdc_rd), .sd_wr(fdc_wr),
	.sd_ack(fdc_busy), .sd_buff_addr(sd_byte_index), .sd_buff_dout(sd_rd_data),
	.sd_buff_din(fdc_wr_data), .sd_dout_strobe(sd_rd_byte_strobe && !rsrc_ld),

	.UART_TXD(), .UART_RXD(1'b1), .UART_RTS(), .UART_CTS(1'b0), .UART_DTR(), .UART_DSR(1'b0),
	.uart_mode(8'd0), .uart_speed(32'd9600),

	.mem_a_addr(mem_a_addr), .mem_a_we(mem_a_we), .mem_a_din(mem_a_din), .mem_a_dout(mem_a_dout), .mem_a_stall(mem_a_stall),
	.mem_b_addr(mem_b_addr), .mem_b_we(mem_b_we), .mem_b_din(mem_b_din), .mem_b_dout(mem_b_dout), .mem_b_stall(mem_b_stall)
);

// ------------------------------------------------------------------
// video: core or test pattern -> retimer -> HDMI
// ------------------------------------------------------------------
wire        tp_ce, tp_hb, tp_vb;
wire [5:0]  tp_r, tp_g, tp_b;
testpat testpat_i (.clk(clk_sys), .ce_pix(tp_ce), .r6(tp_r), .g6(tp_g), .b6(tp_b), .hblank(tp_hb), .vblank(tp_vb));

wire use_tp = system_testpat || !rom_ok;

wire        v_ce = use_tp ? tp_ce : core_ce;
wire        v_hb = use_tp ? tp_hb : core_hb;
wire        v_vb = use_tp ? tp_vb : core_vb;
wire [5:0]  v_r  = use_tp ? tp_r : core_rgb[23:18];
wire [5:0]  v_g  = use_tp ? tp_g : core_rgb[15:10];
wire [5:0]  v_b  = use_tp ? tp_b : core_rgb[7:2];

// 9 bit unsigned sound -> signed 16 bit, with the OSD volume
wire signed [15:0] snd = $signed({1'b0, audiomix, 6'b000000}) - 16'sd16384;
wire signed [15:0] audio_vol = (system_volume == 2'd0) ? 16'sd0 :
                               (system_volume == 2'd1) ? (snd >>> 2) :
                               (system_volume == 2'd2) ? (snd >>> 1) : snd;

video_out video_out_i (
	.clk_sys(clk_sys), .clk_pix(clk_pix), .clk_pix5(clk_pix5), .rst_n(locked),
	.ce_pix(v_ce), .r6(v_r), .g6(v_g), .b6(v_b), .hblank(v_hb), .vblank(v_vb),
	.mcu_start(mcu_start), .mcu_osd_strobe(mcu_osd_strobe), .mcu_data(mcu_data_out), .osd_status(),
	.audio(audio_vol), .scanlines(system_scanlines),
	.tmds_clk_n(tmds_clk_n), .tmds_clk_p(tmds_clk_p), .tmds_d_n(tmds_d_n), .tmds_d_p(tmds_d_p)
);

endmodule
