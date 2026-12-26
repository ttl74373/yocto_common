library IEEE;
use IEEE.STD_LOGIC_1164.ALL;

-- KR260 target-specific wrapper for the target-agnostic mpsoc_0_top module.
entity mpsoc_0_top_kr260 is
  port (
    som240_1_connector_pmod1_gpio_tri_io : inout STD_LOGIC_VECTOR(7 downto 0)
  );
end entity mpsoc_0_top_kr260;

architecture wrapper of mpsoc_0_top_kr260 is
begin
  target_agnostic_top : entity work.mpsoc_0_top
    port map (
      gpio => som240_1_connector_pmod1_gpio_tri_io
    );
end architecture wrapper;
