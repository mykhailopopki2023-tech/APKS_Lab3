
library ieee;
use ieee.std_logic_1164.all;

-- Testbench for I2C clock divider

entity tb_i2c_clock_divider is
end entity tb_i2c_clock_divider;

architecture sim of tb_i2c_clock_divider is

    constant CLK_PERIOD : time := 20 ns;

    -- Expected interval between tick pulses:
    -- 250 cycles * 20 ns = 5 us
    constant HALF_SCL_PERIOD : time := 5 us;
    constant EXPECTED_TICK_COUNT : natural := 6;

    signal clk         : std_logic := '0';
    signal reset_n     : std_logic := '0';
    signal enable      : std_logic := '0';
    signal tick        : std_logic;
    signal observed_tick_count : natural := 0;
    
    -- Simulation-only representation of the SCL signal
    signal scl_preview : std_logic := '1';

begin

    -- System clock generation: 50 MHz
    clk <= not clk after CLK_PERIOD / 2;

    -- Unit Under Test
    uut: entity work.i2c_clock_divider
        generic map (
            CLK_FREQ_HZ => 50_000_000,
            I2C_FREQ_HZ => 100_000
        )
        port map (
            clk     => clk,
            reset_n => reset_n,
            enable  => enable,
            tick    => tick
        );

    -- Reset and enable sequence
    stimulus: process
    begin
        reset_n <= '0';
        enable  <= '0';

        wait for 100 ns;

        reset_n <= '1';
        enable  <= '1';

        wait for 30 us;

        enable <= '0';

        wait for 100 ns;

        assert observed_tick_count = EXPECTED_TICK_COUNT
            report "Unexpected number of tick pulses"
            severity failure;

        assert tick = '0'
            report "tick remained active after the divider was disabled"
            severity failure;

        report "Clock divider simulation completed"
            severity note;

        wait;
    end process;

    -- Check tick interval and display SCL preview
    monitor: process(clk)

        variable last_tick_time : time := 0 ns;
        variable tick_count : natural := 0;

    begin
        if rising_edge(clk) then

            if tick = '1' then

                if tick_count > 0 then
                    assert now - last_tick_time = HALF_SCL_PERIOD
                        report "Incorrect tick interval!"
                        severity error;
                end if;

                last_tick_time := now;
                tick_count := tick_count + 1;
                observed_tick_count <= tick_count;

                -- Toggle simulation-only SCL preview
                scl_preview <= not scl_preview;

            end if;

        end if;
    end process;

end architecture sim;
