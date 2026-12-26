library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- KR260 target-specific VHDL top level for mpsoc_0_top.
-- It instantiates the block diagram generated from
-- pl/images/mpsoc_0_top/kr260/ip/block_diagram.tcl. The block diagram
-- contains the Zynq PS, AXI interconnect/DMA/GPIO, and the target-agnostic
-- mpsoc_0_top module (which instantiates my_module).
entity mpsoc_0_top_kr260 is
  port (
    som240_1_connector_pmod1_gpio_tri_io : inout STD_LOGIC_VECTOR(7 downto 0)
  );
end entity mpsoc_0_top_kr260;

architecture wrapper of mpsoc_0_top_kr260 is
  component design_1_wrapper is
    port (
      som240_1_connector_pmod1_gpio_tri_io : inout STD_LOGIC_VECTOR(7 downto 0)
    );
  end component design_1_wrapper;
begin
  block_diagram_inst : design_1_wrapper
    port map (
      som240_1_connector_pmod1_gpio_tri_io => som240_1_connector_pmod1_gpio_tri_io
    );
end architecture wrapper;
