# HDMI TMDS pins
set_property PACKAGE_PIN L17 [get_ports TMDS_0_0_clk_n]
set_property PACKAGE_PIN L16 [get_ports TMDS_0_0_clk_p]
set_property PACKAGE_PIN K18 [get_ports {TMDS_0_0_data_n[0]}]
set_property PACKAGE_PIN K17 [get_ports {TMDS_0_0_data_p[0]}]
set_property PACKAGE_PIN J19 [get_ports {TMDS_0_0_data_n[1]}]
set_property PACKAGE_PIN K19 [get_ports {TMDS_0_0_data_p[1]}]
set_property PACKAGE_PIN H18 [get_ports {TMDS_0_0_data_n[2]}]
set_property PACKAGE_PIN J18 [get_ports {TMDS_0_0_data_p[2]}]

set_property IOSTANDARD TMDS_33 [get_ports TMDS_0_0_clk_p]
set_property IOSTANDARD TMDS_33 [get_ports TMDS_0_0_clk_n]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_0_0_data_p[*]}]
set_property IOSTANDARD TMDS_33 [get_ports {TMDS_0_0_data_n[*]}]

# LEDs
set_property PACKAGE_PIN R14 [get_ports {video_locked_led_0[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {video_locked_led_0[0]}]

set_property PACKAGE_PIN P14 [get_ports underflow_0_0]
set_property IOSTANDARD LVCMOS33 [get_ports underflow_0_0]

set_property PACKAGE_PIN N16 [get_ports dbg_tvalid_0]
set_property IOSTANDARD LVCMOS33 [get_ports dbg_tvalid_0]

set_property PACKAGE_PIN M14 [get_ports dbg_tready_0]
set_property IOSTANDARD LVCMOS33 [get_ports dbg_tready_0]

set_property PACKAGE_PIN Y16 [get_ports dbg_tlast_0]
set_property IOSTANDARD LVCMOS33 [get_ports dbg_tlast_0]

set_property PACKAGE_PIN V17 [get_ports dbg_tuser_0]
set_property IOSTANDARD LVCMOS33 [get_ports dbg_tuser_0]

set_property SEVERITY {Warning} [get_drc_checks REQP-1348]

set_false_path -from [get_clocks clk_fpga_0] -to [get_clocks clk_out1_bd_hdmi_clk_wiz_0_0]
set_false_path -from [get_clocks clk_out1_bd_hdmi_clk_wiz_0_0] -to [get_clocks clk_fpga_0]

set_multicycle_path 2 -setup -from [get_cells {overlay_bd_i/sprite_v1_0_0/inst/u_core/scan_slot_reg[*]}]
set_multicycle_path 1 -hold  -from [get_cells {overlay_bd_i/sprite_v1_0_0/inst/u_core/scan_slot_reg[*]}]