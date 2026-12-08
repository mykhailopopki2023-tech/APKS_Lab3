library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;

entity i2c_tb is
end entity;

architecture sim of i2c_tb is
    constant CLK_PERIOD : time := 20 ns;
    constant DEVICE_ADDRESS : std_logic_vector(6 downto 0) := "1010000";
    signal clk           : std_logic := '0';
    signal reset_n       : std_logic := '0';
    signal start         : std_logic := '0';
    signal address       : std_logic_vector(6 downto 0) := DEVICE_ADDRESS;
    signal read_mode     : std_logic := '0';
    signal data_in       : std_logic_vector(7 downto 0) := (others => '0');
    signal data_out      : std_logic_vector(7 downto 0);
    signal data_valid    : std_logic;
    signal read_valid_seen : std_logic := '0';
    signal busy          : std_logic;
    signal done          : std_logic;
    signal ack_error     : std_logic;
    signal scl           : std_logic := 'H';
    signal sda           : std_logic := 'H';
    signal address_ack   : std_logic := '1';
    signal data_ack      : std_logic := '1';
    signal read_data     : std_logic_vector(7 downto 0) := x"A5";
    signal address_seen  : std_logic;
    signal read_selected : std_logic;
    signal data_seen     : std_logic;
    signal master_nack_seen : std_logic;
    signal address_value : std_logic_vector(7 downto 0);
    signal received_data : std_logic_vector(7 downto 0);
    signal stop_count    : natural;
begin
    clk <= not clk after CLK_PERIOD / 2;
    -- Weak-high drivers model pull-up resistors on the open-drain bus.
    scl <= 'H';
    sda <= 'H';

    dut: entity work.i2c_master
        generic map (CLK_FREQ_HZ => 50_000_000, I2C_FREQ_HZ => 100_000)
        port map (
            clk => clk, reset_n => reset_n, start => start,
            address => address, read_mode => read_mode, data_in => data_in,
            data_out => data_out, data_valid => data_valid,
            busy => busy, done => done,
            ack_error => ack_error, scl => scl, sda => sda
        );

    slave: entity work.i2c_slave_model
        generic map (SLAVE_ADDRESS => DEVICE_ADDRESS)
        port map (
            reset_n => reset_n, scl => scl, sda => sda,
            address_ack => address_ack, data_ack => data_ack,
            read_data => read_data, address_seen => address_seen,
            read_selected => read_selected, data_seen => data_seen,
            master_nack_seen => master_nack_seen,
            address_value => address_value, received_data => received_data,
            stop_count => stop_count
        );

    stimulus: process
        procedure issue_command(
            constant command_read : in std_logic;
            constant command_data : in std_logic_vector(7 downto 0);
            constant expected_error : in std_logic
        ) is
        begin
            if busy = '1' then
                wait until busy = '0';
            end if;
            read_mode <= command_read;
            data_in <= command_data;
            wait for 40 ns;
            start <= '1';
            wait for 40 ns;
            start <= '0';
            wait until done = '1' for 1 ms;
            assert done = '1'
                report "I2C transaction timed out"
                severity failure;
            assert ack_error = expected_error
                report "Unexpected ACK/NACK result"
                severity failure;
            wait for 40 ns;
        end procedure;
    begin
        reset_n <= '0';
        wait for 100 ns;
        reset_n <= '1';
        wait for 100 ns;

        -- Address ACK and data ACK: address + one write byte + STOP.
        address_ack <= '1';
        data_ack <= '1';
        issue_command('0', x"3C", '0');
        assert address_seen = '1' and address_value = DEVICE_ADDRESS & '0'
            report "Write address was not received MSB first"
            severity failure;
        assert data_seen = '1' and received_data = x"3C"
            report "Write data byte was not received correctly"
            severity failure;
        assert stop_count = 1
            report "STOP was not detected after the acknowledged write"
            severity failure;

        -- Address NACK must stop before sending the data byte.
        address_ack <= '0';
        issue_command('0', x"96", '1');
        assert address_seen = '1' and data_seen = '0'
            report "Address NACK was not handled before the data phase"
            severity failure;
        assert stop_count = 2
            report "STOP was not detected after address NACK"
            severity failure;

        -- Data NACK is reported while STOP is still generated.
        address_ack <= '1';
        data_ack <= '0';
        issue_command('0', x"5A", '1');
        assert data_seen = '1' and received_data = x"5A"
            report "Data NACK transaction did not transmit the byte"
            severity failure;
        assert stop_count = 3
            report "STOP was not detected after data NACK"
            severity failure;

        -- Single-byte read ends with the master's NACK and a STOP.
        data_ack <= '1';
        read_data <= x"A6";
        issue_command('1', x"00", '0');
        assert address_seen = '1' and address_value = DEVICE_ADDRESS & '1'
            report "Read address/RW bit was not sent correctly"
            severity failure;
        assert read_selected = '1' and data_out = x"A6"
            report "Received read byte did not match the slave data"
            severity failure;
        assert read_valid_seen = '1'
            report "Receive data-valid strobe was not asserted"
            severity failure;
        assert master_nack_seen = '1'
            report "Master did not send NACK after the one-byte read"
            severity failure;
        assert stop_count = 4
            report "STOP was not detected after the read"
            severity failure;

        report "I2C master tests passed: write ACK, address NACK, data NACK, read and STOP"
            severity note;
        stop;
        wait;
    end process;

    process(clk, reset_n)
    begin
        if reset_n = '0' then
            read_valid_seen <= '0';
        elsif rising_edge(clk) then
            if data_valid = '1' then read_valid_seen <= '1'; end if;
        end if;
    end process;

    -- Each active SCL high/low phase must last exactly half the 100 kHz period.
    bus_timing_check: process(scl, sda, reset_n)
        variable transaction_active : boolean := false;
        variable have_scl_edge      : boolean := false;
        variable last_scl_edge      : time := 0 ns;
        variable previous_sda       : std_logic := '1';
    begin
        if reset_n = '0' then
            transaction_active := false;
            have_scl_edge := false;
            last_scl_edge := now;
            previous_sda := '1';
        elsif sda'event and to_x01(scl) = '1' then
            if previous_sda = '1' and to_x01(sda) = '0' then
                transaction_active := true;
                have_scl_edge := false;
            elsif previous_sda = '0' and to_x01(sda) = '1' then
                transaction_active := false;
                have_scl_edge := false;
            end if;
            previous_sda := to_x01(sda);
        elsif rising_edge(scl) or falling_edge(scl) then
            if transaction_active then
                if have_scl_edge then
                    assert now - last_scl_edge = 5 us
                        report "I2C SCL half-period is " & time'image(now - last_scl_edge) &
                               " instead of 5 us"
                        severity failure;
                end if;
                last_scl_edge := now;
                have_scl_edge := true;
            end if;
            previous_sda := to_x01(sda);
        end if;
    end process;
end architecture;
