library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- Small open-drain slave model for a single addressed byte transaction.
entity i2c_slave_model is
    generic (SLAVE_ADDRESS : std_logic_vector(6 downto 0) := "1010000");
    port (
        reset_n       : in    std_logic;
        scl           : in    std_logic;
        sda           : inout std_logic;
        address_ack   : in    std_logic := '1';
        data_ack      : in    std_logic := '1';
        read_data     : in    std_logic_vector(7 downto 0) := x"A5";
        address_seen  : out   std_logic;
        read_selected : out   std_logic;
        data_seen     : out   std_logic;
        master_nack_seen : out std_logic;
        address_value : out   std_logic_vector(7 downto 0);
        received_data : out   std_logic_vector(7 downto 0);
        stop_count    : out   natural
    );
end entity;

architecture simulation of i2c_slave_model is
    type state_t is (WAIT_START, ADDRESS_BITS, ADDRESS_ACK_SETUP,
                     ADDRESS_ACK_CLOCK, ADDRESS_ACK_RELEASE,
                     WRITE_BITS, DATA_ACK_SETUP, DATA_ACK_CLOCK,
                     DATA_ACK_RELEASE, READ_BITS, MASTER_NACK,
                     MASTER_NACK_CLOCK, WAIT_STOP);
    signal state       : state_t := WAIT_START;
    signal scl_logic   : std_logic;
    signal sda_logic   : std_logic;
    signal slave_sda_low : std_logic := '0';
    signal address_seen_r : std_logic := '0';
    signal read_selected_r : std_logic := '0';
    signal data_seen_r : std_logic := '0';
    signal master_nack_seen_r : std_logic := '0';
    signal address_value_r : std_logic_vector(7 downto 0) := (others => '0');
    signal received_data_r : std_logic_vector(7 downto 0) := (others => '0');
    signal stop_count_r : natural := 0;
    signal shift_reg   : std_logic_vector(7 downto 0) := (others => '0');
    signal bit_index   : integer range 0 to 7 := 7;
begin
    scl_logic <= to_x01(scl);
    sda_logic <= to_x01(sda);
    sda <= '0' when slave_sda_low = '1' else 'Z';
    address_seen <= address_seen_r;
    read_selected <= read_selected_r;
    data_seen <= data_seen_r;
    master_nack_seen <= master_nack_seen_r;
    address_value <= address_value_r;
    received_data <= received_data_r;
    stop_count <= stop_count_r;

    process(scl_logic, sda_logic, reset_n)
    begin
        if reset_n = '0' then
            state <= WAIT_START;
            slave_sda_low <= '0';
            address_seen_r <= '0';
            read_selected_r <= '0';
            data_seen_r <= '0';
            master_nack_seen_r <= '0';
            address_value_r <= (others => '0');
            received_data_r <= (others => '0');
            shift_reg <= (others => '0');
            bit_index <= 7;
            stop_count_r <= 0;
        elsif sda_logic'event and scl_logic = '1' then
            if sda_logic = '0' then
                state <= ADDRESS_BITS;
                slave_sda_low <= '0';
                address_seen_r <= '0';
                data_seen_r <= '0';
                shift_reg <= (others => '0');
                bit_index <= 7;
            else
                state <= WAIT_START;
                slave_sda_low <= '0';
                stop_count_r <= stop_count_r + 1;
            end if;
        elsif rising_edge(scl_logic) then
            case state is
                when ADDRESS_BITS =>
                    shift_reg(bit_index) <= sda_logic;
                    if bit_index = 0 then
                        address_value_r <= shift_reg(7 downto 1) & sda_logic;
                        address_seen_r <= '1' when
                            shift_reg(7 downto 1) = SLAVE_ADDRESS else '0';
                        read_selected_r <= sda_logic;
                        state <= ADDRESS_ACK_SETUP;
                    else
                        bit_index <= bit_index - 1;
                    end if;
                when ADDRESS_ACK_CLOCK =>
                    state <= ADDRESS_ACK_RELEASE;
                when WRITE_BITS =>
                    shift_reg(bit_index) <= sda_logic;
                    if bit_index = 0 then
                        received_data_r <= shift_reg(7 downto 1) & sda_logic;
                        data_seen_r <= '1';
                        state <= DATA_ACK_SETUP;
                    else
                        bit_index <= bit_index - 1;
                    end if;
                when DATA_ACK_CLOCK =>
                    state <= DATA_ACK_RELEASE;
                when READ_BITS =>
                    if bit_index = 0 then
                        state <= MASTER_NACK;
                    else
                        bit_index <= bit_index - 1;
                    end if;
                when MASTER_NACK_CLOCK =>
                    master_nack_seen_r <= sda_logic;
                    state <= WAIT_STOP;
                when others => null;
            end case;
        elsif falling_edge(scl_logic) then
            case state is
                when ADDRESS_ACK_SETUP =>
                    if address_seen_r = '1' and address_ack = '1' then
                        slave_sda_low <= '1';
                    else
                        slave_sda_low <= '0';
                    end if;
                    state <= ADDRESS_ACK_CLOCK;
                when ADDRESS_ACK_RELEASE =>
                    slave_sda_low <= '0';
                    if address_seen_r = '1' and address_ack = '1' then
                        bit_index <= 7;
                        if read_selected_r = '1' then
                            state <= READ_BITS;
                            slave_sda_low <= not read_data(7);
                        else
                            state <= WRITE_BITS;
                        end if;
                    else
                        state <= WAIT_STOP;
                    end if;
                when DATA_ACK_SETUP =>
                    if data_ack = '1' then slave_sda_low <= '1';
                    else slave_sda_low <= '0'; end if;
                    state <= DATA_ACK_CLOCK;
                when DATA_ACK_RELEASE =>
                    slave_sda_low <= '0';
                    state <= WAIT_STOP;
                when READ_BITS =>
                    slave_sda_low <= not read_data(bit_index);
                when MASTER_NACK =>
                    slave_sda_low <= '0';
                    state <= MASTER_NACK_CLOCK;
                when others => null;
            end case;
        end if;
    end process;
end architecture;
