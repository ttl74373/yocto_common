library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- Target-agnostic PL top level for the mpsoc_0_top image.
-- Target wrappers (under pl/images/<image>/<target>/) instantiate this
-- entity and map board-specific pins/connectors to the generic ports below.
entity mpsoc_0_top is
  port (
    gpio : inout STD_LOGIC_VECTOR(7 downto 0)
  );
end entity mpsoc_0_top;

architecture rtl of mpsoc_0_top is
  component design_1_wrapper is
    port (
      som240_1_connector_pmod1_gpio_tri_io : inout STD_LOGIC_VECTOR(7 downto 0)
    );
  end component design_1_wrapper;
begin
  design_1_wrapper_inst : design_1_wrapper
    port map (
      som240_1_connector_pmod1_gpio_tri_io => gpio
    );
end architecture rtl;
