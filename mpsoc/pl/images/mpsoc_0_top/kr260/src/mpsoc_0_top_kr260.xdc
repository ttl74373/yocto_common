# KR260 board-specific constraints for mpsoc_0_top_kr260.
# Pin locations and IOSTANDARD for the PMOD1 GPIO connector are supplied by
# the KR260 board part. The connector is used as an asynchronous board-level
# interface, so constrain its paths as false paths.

set_false_path -from [get_ports {som240_1_connector_pmod1_gpio_tri_io[*]}]
set_false_path -to [get_ports {som240_1_connector_pmod1_gpio_tri_io[*]}]
