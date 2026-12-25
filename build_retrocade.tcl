set_device GW2A-LV18PG256C8/I7 -name GW2A-18C

add_file retro/hdmi/audio_clock_regeneration_packet.sv
add_file retro/hdmi/audio_info_frame.sv
add_file retro/hdmi/audio_sample_packet.sv
add_file retro/hdmi/auxiliary_video_information_info_frame.sv
add_file retro/hdmi/hdmi.sv
add_file retro/hdmi/packet_assembler.sv
add_file retro/hdmi/packet_picker.sv
add_file retro/hdmi/serializer.sv
add_file retro/hdmi/source_product_description_info_frame.sv
add_file retro/hdmi/tmds_channel.sv
add_file retro/misc/hid.v
add_file retro/misc/mcu_spi.v
add_file retro/misc/osd_u8g2.v
add_file retro/misc/sector_dpram.v
add_file retro/misc/sd_card.v
add_file retro/misc/sd_rw.v
add_file retro/misc/sdcmd_ctrl.v
add_file retro/flash_rom_boot.v
add_file retro/kbd_map.v
add_file retro/pll.v
add_file retro/sd_loader.v
add_file retro/sdram16.v
add_file retro/sysctrl_trs.v
add_file retro/testpat.v
add_file retro/video_out.v
add_file retro/trs80nano.sv
add_file rtl/cmd_loader.sv
add_file rtl/keyboard.sv
add_file rtl/ym2149.sv
add_file rtl/z80_regset.sv
add_file rtl/dpram.v
add_file rtl/fdc1771/fdc1771.sv
add_file rtl/fdc1771/floppy.v
add_file rtl/micro_rs232.vhd
add_file rtl/T80/T80_Reg.vhd
add_file rtl/T80/T80_MCode.vhd
add_file rtl/T80/T80_ALU.vhd
add_file rtl/T80/T80.vhd
add_file rtl/T80/T80pa.vhd
add_file rtl/T80/T80s.vhd
add_file rtl/videoctrl.vhd
add_file rtl/trs80.vhd
add_file retro/trs80nano.cst
add_file retro/trs80nano.sdc

set_option -synthesis_tool gowinsynthesis
set_option -output_base_name trs80nano_retrocade
set_option -verilog_std sysv2017
set_option -vhdl_std vhd2008
set_option -top_module trs80nano
set_option -use_mspi_as_gpio 1
set_option -use_sspi_as_gpio 1
set_option -use_done_as_gpio 0
set_option -use_ready_as_gpio 0
set_option -use_jtag_as_gpio 0
set_option -print_all_synthesis_warning 1
set_option -rw_check_on_ram 0
set_option -user_code 00000001
set_option -bit_security 1
set_option -power_on_reset_monitor 1
set_option -timing_driven 1
set_option -ireg_in_iob 1
set_option -oreg_in_iob 1
set_option -ioreg_in_iob 1
set_option -multi_boot 0
set_option -mspi_jump 0
set_option -cst_warn_to_error 1
set_option -rpt_auto_place_io_info 1
set_option -correct_hold_violation 1

#run syn
run all
