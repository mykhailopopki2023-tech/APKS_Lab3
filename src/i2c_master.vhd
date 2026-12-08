library ieee;
use ieee.std_logic_1164.all;

-- Byte-oriented I2C master. One command performs one address plus one byte.
-- The resolved inout ports are open-drain: this master only drives '0' or 'Z'.
entity i2c_master is
    generic (
        CLK_FREQ_HZ : positive := 50_000_000;
        I2C_FREQ_HZ : positive := 100_000
    );
    port (
        clk       : in    std_logic;
        reset_n   : in    std_logic;
        start     : in    std_logic;
        address   : in    std_logic_vector(6 downto 0);
        read_mode : in    std_logic;
        data_in   : in    std_logic_vector(7 downto 0);
        data_out  : out   std_logic_vector(7 downto 0);
        data_valid: out   std_logic;
        busy      : out   std_logic;
        done      : out   std_logic;
        ack_error : out   std_logic;
        scl       : inout std_logic;
        sda       : inout std_logic
    );
end entity;

architecture rtl of i2c_master is
    signal tick              : std_logic;
    signal divider_enable    : std_logic;
    signal start_d           : std_logic := '0';
    signal tx_start          : std_logic := '0';
    signal command_address   : std_logic_vector(6 downto 0) := (others => '0');
    signal command_data      : std_logic_vector(7 downto 0) := (others => '0');
    signal command_read      : std_logic := '0';
    signal tx_read_start     : std_logic;
    signal tx_read_done      : std_logic;
    signal tx_scl_low        : std_logic;
    signal tx_sda_low        : std_logic;
    signal rx_scl_low        : std_logic;
    signal rx_sda_low        : std_logic;
    signal tx_busy           : std_logic;
    signal rx_busy           : std_logic;
    signal tx_done           : std_logic;
    signal tx_ack_error      : std_logic;
    signal rx_data            : std_logic_vector(7 downto 0);
    signal rx_valid           : std_logic;
    signal scl_drive_low      : std_logic;
    signal sda_drive_low      : std_logic;
begin
    busy <= tx_busy or rx_busy or tx_start;
    done <= tx_done;
    ack_error <= tx_ack_error;
    data_out <= rx_data;
    data_valid <= rx_valid;
    divider_enable <= tx_busy or rx_busy or tx_start;
    scl_drive_low <= tx_scl_low or rx_scl_low;
    sda_drive_low <= tx_sda_low or rx_sda_low;

    scl <= '0' when scl_drive_low = '1' else 'Z';
    sda <= '0' when sda_drive_low = '1' else 'Z';

    divider: entity work.i2c_clock_divider
        generic map (
            CLK_FREQ_HZ => CLK_FREQ_HZ,
            I2C_FREQ_HZ => I2C_FREQ_HZ
        )
        port map (
            clk => clk,
            reset_n => reset_n,
            enable => divider_enable,
            tick => tick
        );

    transmitter: entity work.i2c_tx
        port map (
            clk => clk,
            reset_n => reset_n,
            tick => tick,
            start => tx_start,
            address => command_address,
            read_mode => command_read,
            data_byte => command_data,
            sda_i => sda,
            scl_i => scl,
            read_start => tx_read_start,
            read_done => tx_read_done,
            scl_drive_low => tx_scl_low,
            sda_drive_low => tx_sda_low,
            busy => tx_busy,
            done => tx_done,
            ack_error => tx_ack_error
        );

    receiver: entity work.i2c_rx
        port map (
            clk => clk,
            reset_n => reset_n,
            tick => tick,
            start => tx_read_start,
            sda_i => sda,
            scl_i => scl,
            scl_drive_low => rx_scl_low,
            sda_drive_low => rx_sda_low,
            data_out => rx_data,
            data_valid => rx_valid,
            busy => rx_busy,
            done => tx_read_done
        );

    -- Latch commands on the rising edge of start. Inputs may then change
    -- while the serial transaction is in progress.
    process(clk, reset_n)
    begin
        if reset_n = '0' then
            start_d <= '0';
            tx_start <= '0';
            command_address <= (others => '0');
            command_data <= (others => '0');
            command_read <= '0';
        elsif rising_edge(clk) then
            start_d <= start;
            tx_start <= '0';
            if start = '1' and start_d = '0' and
               tx_busy = '0' and rx_busy = '0' and tx_start = '0' then
                command_address <= address;
                command_data <= data_in;
                command_read <= read_mode;
                tx_start <= '1';
            end if;
        end if;
    end process;
end architecture;
