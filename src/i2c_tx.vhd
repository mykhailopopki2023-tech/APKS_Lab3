library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- One-byte I2C master transmitter. It sends the address/RW bit and, for a
-- write, one data byte. For a read it hands the bus to i2c_rx after address ACK.
entity i2c_tx is
    port (
        clk             : in  std_logic;
        reset_n         : in  std_logic;
        tick            : in  std_logic;
        start           : in  std_logic;
        address         : in  std_logic_vector(6 downto 0);
        read_mode       : in  std_logic;
        data_byte       : in  std_logic_vector(7 downto 0);
        sda_i           : in  std_logic;
        scl_i           : in  std_logic;
        read_start      : out std_logic;
        read_done       : in  std_logic;
        scl_drive_low   : out std_logic;
        sda_drive_low   : out std_logic;
        busy            : out std_logic;
        done            : out std_logic;
        ack_error       : out std_logic
    );
end entity;

architecture rtl of i2c_tx is
    type state_t is (IDLE, START_HOLD, ADDRESS_LOW, ADDRESS_HIGH,
                     ADDRESS_ACK_LOW, ADDRESS_ACK_HIGH,
                     DATA_LOW, DATA_HIGH, DATA_ACK_LOW, DATA_ACK_HIGH,
                     WAIT_READ, STOP_LOW, STOP_HIGH, STOP_RELEASE);
    signal state       : state_t := IDLE;
    signal address_rw  : std_logic_vector(7 downto 0) := (others => '0');
    signal data_shift  : std_logic_vector(7 downto 0) := (others => '0');
    signal bit_index   : integer range 0 to 7 := 7;
    signal read_mode_r : std_logic := '0';
    signal done_r      : std_logic := '0';
    signal ack_error_r : std_logic := '0';
begin
    busy      <= '0' when state = IDLE else '1';
    done      <= done_r;
    ack_error <= ack_error_r;
    read_start <= '1' when state = ADDRESS_ACK_HIGH and tick = '1' and
                            to_x01(sda_i) = '0' and read_mode_r = '1' else '0';

    -- Open-drain controls: '1' means pull the line low; '0' means release it.
    scl_drive_low <= '1' when state = ADDRESS_LOW or state = ADDRESS_ACK_LOW or
                              state = DATA_LOW or state = DATA_ACK_LOW or
                              state = STOP_LOW else '0';
    sda_drive_low <= '1' when state = START_HOLD or state = STOP_LOW or
                              state = STOP_HIGH or
                              ((state = ADDRESS_LOW or state = ADDRESS_HIGH) and
                               address_rw(bit_index) = '0') or
                              ((state = DATA_LOW or state = DATA_HIGH) and
                               data_shift(bit_index) = '0') else '0';

    process(clk, reset_n)
    begin
        if reset_n = '0' then
            state        <= IDLE;
            address_rw   <= (others => '0');
            data_shift   <= (others => '0');
            bit_index    <= 7;
            read_mode_r  <= '0';
            done_r       <= '0';
            ack_error_r  <= '0';
        elsif rising_edge(clk) then
            done_r       <= '0';

            case state is
                when IDLE =>
                    if start = '1' then
                        address_rw <= address & read_mode;
                        data_shift <= data_byte;
                        read_mode_r <= read_mode;
                        bit_index <= 7;
                        ack_error_r <= '0';
                        state <= START_HOLD;
                    end if;

                when START_HOLD =>
                    if tick = '1' then
                        state <= ADDRESS_LOW;
                    end if;

                when ADDRESS_LOW =>
                    if tick = '1' then state <= ADDRESS_HIGH; end if;

                when ADDRESS_HIGH =>
                    if tick = '1' and to_x01(scl_i) = '1' then
                        if bit_index = 0 then
                            state <= ADDRESS_ACK_LOW;
                        else
                            bit_index <= bit_index - 1;
                            state <= ADDRESS_LOW;
                        end if;
                    end if;

                when ADDRESS_ACK_LOW =>
                    if tick = '1' then state <= ADDRESS_ACK_HIGH; end if;

                when ADDRESS_ACK_HIGH =>
                    if tick = '1' and to_x01(scl_i) = '1' then
                        if to_x01(sda_i) = '1' then
                            ack_error_r <= '1';
                            state <= STOP_LOW;
                        elsif read_mode_r = '1' then
                            state <= WAIT_READ;
                        else
                            bit_index <= 7;
                            state <= DATA_LOW;
                        end if;
                    end if;

                when DATA_LOW =>
                    if tick = '1' then state <= DATA_HIGH; end if;

                when DATA_HIGH =>
                    if tick = '1' and to_x01(scl_i) = '1' then
                        if bit_index = 0 then
                            state <= DATA_ACK_LOW;
                        else
                            bit_index <= bit_index - 1;
                            state <= DATA_LOW;
                        end if;
                    end if;

                when DATA_ACK_LOW =>
                    if tick = '1' then state <= DATA_ACK_HIGH; end if;

                when DATA_ACK_HIGH =>
                    if tick = '1' and to_x01(scl_i) = '1' then
                        if to_x01(sda_i) = '1' then ack_error_r <= '1'; end if;
                        state <= STOP_LOW;
                    end if;

                when WAIT_READ =>
                    if tick = '1' and read_done = '1' then state <= STOP_LOW; end if;

                when STOP_LOW =>
                    if tick = '1' then state <= STOP_HIGH; end if;

                when STOP_HIGH =>
                    if tick = '1' and to_x01(scl_i) = '1' then
                        state <= STOP_RELEASE;
                    end if;

                when STOP_RELEASE =>
                    if tick = '1' then
                        done_r <= '1';
                        state <= IDLE;
                    end if;
            end case;
        end if;
    end process;
end architecture;
