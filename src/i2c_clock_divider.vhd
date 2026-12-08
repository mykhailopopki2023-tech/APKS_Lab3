
library ieee;
use ieee.std_logic_1164.all;

-- I2C clock divider
-- Generates one clock-enable pulse every half period of SCL.

entity i2c_clock_divider is
    generic (
        CLK_FREQ_HZ : positive := 50_000_000;
        I2C_FREQ_HZ : positive := 100_000
    );
    port (
        clk     : in  std_logic;
        reset_n : in  std_logic;
        enable  : in  std_logic;
        tick    : out std_logic
    );
end entity i2c_clock_divider;

architecture rtl of i2c_clock_divider is

    -- Number of system clock cycles in half of the SCL period
    constant HALF_PERIOD_CYCLES : positive :=
        CLK_FREQ_HZ / (2 * I2C_FREQ_HZ);

    -- Counter for system clock cycles
    signal counter : natural range 0 to HALF_PERIOD_CYCLES - 1 := 0;

    -- Internal clock-enable pulse
    signal tick_reg : std_logic := '0';

begin

    tick <= tick_reg;

    -- Check the selected frequency parameters
    assert CLK_FREQ_HZ >= 2 * I2C_FREQ_HZ
        report "Invalid clock frequencies"
        severity failure;

    assert CLK_FREQ_HZ mod (2 * I2C_FREQ_HZ) = 0
        report "Clock frequencies do not provide an exact divider"
        severity warning;

    process(clk, reset_n)
    begin
        if reset_n = '0' then
            counter  <= 0;
            tick_reg <= '0';

        elsif rising_edge(clk) then
            tick_reg <= '0';

            if enable = '1' then

                if counter = HALF_PERIOD_CYCLES - 1 then
                    counter  <= 0;
                    tick_reg <= '1';
                else
                    counter <= counter + 1;
                end if;

            else
                counter <= 0;
            end if;

        end if;
    end process;

end architecture rtl;
