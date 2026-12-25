library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_my_module is
end entity tb_my_module;

architecture sim of tb_my_module is
    constant CLK_PERIOD : time := 10 ns;

    signal aclk    : std_logic := '0';
    signal aresetn : std_logic := '0';

    signal awaddr  : std_logic_vector(11 downto 0) := (others => '0');
    signal awprot  : std_logic_vector(2 downto 0)  := (others => '0');
    signal awvalid : std_logic := '0';
    signal awready : std_logic;

    signal wdata   : std_logic_vector(31 downto 0) := (others => '0');
    signal wstrb   : std_logic_vector(3 downto 0)  := (others => '0');
    signal wvalid  : std_logic := '0';
    signal wready  : std_logic;

    signal bresp   : std_logic_vector(1 downto 0);
    signal bvalid  : std_logic;
    signal bready  : std_logic := '0';

    signal araddr  : std_logic_vector(11 downto 0) := (others => '0');
    signal arprot  : std_logic_vector(2 downto 0)  := (others => '0');
    signal arvalid : std_logic := '0';
    signal arready : std_logic;

    signal rdata   : std_logic_vector(31 downto 0);
    signal rresp   : std_logic_vector(1 downto 0);
    signal rvalid  : std_logic;
    signal rready  : std_logic := '0';

    signal done : boolean := false;
begin
    aclk <= not aclk after CLK_PERIOD / 2 when not done else '0';

    dut : entity work.my_module
        port map (
            s_axi_aclk    => aclk,
            s_axi_aresetn => aresetn,
            s_axi_awaddr  => awaddr,
            s_axi_awprot  => awprot,
            s_axi_awvalid => awvalid,
            s_axi_awready => awready,
            s_axi_wdata   => wdata,
            s_axi_wstrb   => wstrb,
            s_axi_wvalid  => wvalid,
            s_axi_wready  => wready,
            s_axi_bresp   => bresp,
            s_axi_bvalid  => bvalid,
            s_axi_bready  => bready,
            s_axi_araddr  => araddr,
            s_axi_arprot  => arprot,
            s_axi_arvalid => arvalid,
            s_axi_arready => arready,
            s_axi_rdata   => rdata,
            s_axi_rresp   => rresp,
            s_axi_rvalid  => rvalid,
            s_axi_rready  => rready
        );

    p_stim : process
        procedure axi_write(
            constant addr : in integer;
            constant data : in std_logic_vector(31 downto 0);
            constant strb : in std_logic_vector(3 downto 0) := "1111"
        ) is
        begin
            awaddr  <= std_logic_vector(to_unsigned(addr, awaddr'length));
            awvalid <= '1';
            wdata   <= data;
            wstrb   <= strb;
            wvalid  <= '1';

            wait for 1 ns;
            while awready /= '1' or wready /= '1' loop
                wait until falling_edge(aclk);
                wait for 1 ns;
            end loop;
            wait until rising_edge(aclk);
            wait for 1 ns;
            awvalid <= '0';
            wvalid  <= '0';

            bready <= '1';
            wait for 1 ns;
            while bvalid /= '1' loop
                wait until falling_edge(aclk);
                wait for 1 ns;
            end loop;
            assert bresp = "00" report "axi_write: unexpected BRESP" severity failure;
            wait until rising_edge(aclk);
            wait for 1 ns;
            bready <= '0';
        end procedure;

        procedure axi_read(
            constant addr : in integer;
            variable data : out std_logic_vector(31 downto 0)
        ) is
        begin
            araddr  <= std_logic_vector(to_unsigned(addr, araddr'length));
            arvalid <= '1';

            wait for 1 ns;
            while arready /= '1' loop
                wait until falling_edge(aclk);
                wait for 1 ns;
            end loop;
            wait until rising_edge(aclk);
            wait for 1 ns;
            arvalid <= '0';

            rready <= '1';
            wait for 1 ns;
            while rvalid /= '1' loop
                wait until falling_edge(aclk);
                wait for 1 ns;
            end loop;
            data := rdata;
            assert rresp = "00" report "axi_read: unexpected RRESP" severity failure;
            wait until rising_edge(aclk);
            wait for 1 ns;
            rready <= '0';
        end procedure;

        variable value : std_logic_vector(31 downto 0);
        variable value2 : std_logic_vector(31 downto 0);
    begin
        wait for 3 * CLK_PERIOD;
        aresetn <= '1';
        wait until falling_edge(aclk);

        axi_read(16#00#, value);
        assert value = x"4D50534F"
            report "magic register mismatch: got " & to_hstring(value)
            severity failure;
        report "magic register OK: " & to_hstring(value);

        axi_write(16#04#, x"A5A5A5A5");
        axi_read(16#04#, value);
        assert value = x"A5A5A5A5"
            report "scratch reg 1 write/readback failed: got " & to_hstring(value)
            severity failure;

        axi_write(16#08#, x"11223344", "0101");
        axi_read(16#08#, value);
        assert value = x"00220044"
            report "byte-strobe write failed: got " & to_hstring(value)
            severity failure;

        axi_write(16#00#, x"00000000");
        axi_read(16#00#, value);
        assert value = x"4D50534F"
            report "magic register was overwritten: got " & to_hstring(value)
            severity failure;

        axi_write(16#20#, x"00001000");
        axi_read(16#20#, value);
        axi_read(16#20#, value2);
        assert unsigned(value) >= 16#00001000# and unsigned(value) < 16#00002000#
            report "counter load failed: got " & to_hstring(value)
            severity failure;
        assert unsigned(value2) > unsigned(value)
            report "counter did not increment: " & to_hstring(value) & " -> " & to_hstring(value2)
            severity failure;

        axi_read(16#24#, value);
        assert value = x"DEADBEEF"
            report "out-of-range read did not return DEADBEEF: got " & to_hstring(value)
            severity failure;

        report "GHDL_SIM_PASS";
        done <= true;
        wait;
    end process;
end architecture sim;
