library ieee;
use ieee.std_logic_1164.all;

-- Receives one byte MSB first and sends NACK to end a single-byte read.
entity i2c_rx is
    port (
        clk           : in  std_logic;
        reset_n       : in  std_logic;
        tick          : in  std_logic;
        start         : in  std_logic;
        sda_i         : in  std_logic;
        scl_i         : in  std_logic;
        scl_drive_low : out std_logic;
        sda_drive_low : out std_logic;
        data_out      : out std_logic_vector(7 downto 0);
        data_valid    : out std_logic;
        busy          : out std_logic;
        done          : out std_logic
    );
end entity;

architecture rtl of i2c_rx is
    type state_t is (IDLE, BIT_LOW, BIT_HIGH, NACK_LOW, NACK_HIGH);
    signal state      : state_t := IDLE;
    signal bit_index  : integer range 0 to 7 := 7;
    signal data_shift : std_logic_vector(7 downto 0) := (others => '0');
    signal data_out_r : std_logic_vector(7 downto 0) := (others => '0');
    signal valid_r    : std_logic := '0';
    signal done_r     : std_logic := '0';
begin
    data_out   <= data_out_r;
    data_valid <= valid_r;
    done       <= done_r;
    busy       <= '0' when state = IDLE else '1';
    scl_drive_low <= '1' when state = BIT_LOW or state = NACK_LOW else '0';
    -- SDA is released for all data bits and for the final NACK.
    sda_drive_low <= '0';

    process(clk, reset_n)
    begin
        if reset_n = '0' then
            state <= IDLE;
            bit_index <= 7;
            data_shift <= (others => '0');
            data_out_r <= (others => '0');
            valid_r <= '0';
            done_r <= '0';
        elsif rising_edge(clk) then
            valid_r <= '0';
            case state is
                when IDLE =>
                    if start = '1' then
                        bit_index <= 7;
                        data_shift <= (others => '0');
                        done_r <= '0';
                        state <= BIT_LOW;
                    end if;
                when BIT_LOW =>
                    if tick = '1' then state <= BIT_HIGH; end if;
                when BIT_HIGH =>
                    if tick = '1' and to_x01(scl_i) = '1' then
                        data_shift(bit_index) <= to_x01(sda_i);
                        if bit_index = 0 then
                            data_out_r <= data_shift(7 downto 1) & to_x01(sda_i);
                            valid_r <= '1';
                            state <= NACK_LOW;
                        else
                            bit_index <= bit_index - 1;
                            state <= BIT_LOW;
                        end if;
                    end if;
                when NACK_LOW =>
                    if tick = '1' then
                        done_r <= '1';
                        state <= NACK_HIGH;
                    end if;
                when NACK_HIGH =>
                    if tick = '1' and to_x01(scl_i) = '1' then
                        state <= IDLE;
                    end if;
            end case;
        end if;
    end process;
end architecture;
