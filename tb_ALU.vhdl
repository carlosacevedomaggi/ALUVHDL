--------------------------------------------------------------------------------
--Carlos Acevedo
-- Description:
-- A self-checking, constrained random test bench for the ALU entity.
-- It uses a behavioral model to check the DUT's outputs.
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_ALU is
end entity tb_ALU;

architecture test of tb_ALU is

    -- Change this constant to test different ALU widths [cite: 291-292]
    constant BITS : natural := 8;

    -- Clock period
    constant CLK_PERIOD : time := 10 ns;

    -- Signals to connect to the DUT (Device Under Test)
    signal RESET : std_logic := '0';
    signal CLOCK : std_logic := '0';
    signal ENABLE: std_logic := '0';
    signal OPCODE: std_logic_vector(3 downto 0);
    signal DIN   : std_logic_vector(BITS-1 downto 0);
    signal DOUT  : std_logic_vector(BITS-1 downto 0);
    signal FLAGS : std_logic_vector(3 downto 0);

    -- LFSR for random stimulus generation [cite: 272]
    shared variable LFSR : std_logic_vector(1 to 23) := "011" & x"C0DED";

    -- Impure function to generate random std_logic_vectors [cite: 273]
    impure function RANDOM (SIZE : natural) return std_logic_vector is
        variable RTN : std_logic_vector(1 to SIZE);
    begin
        for I in 1 to SIZE loop
            -- CCITT 0.151 test pattern [cite: 276]
            LFSR := (LFSR(18) xor LFSR(23)) & LFSR(1 to 22);
            RTN(I) := LFSR(1); -- [cite: 277, 282]
        end loop;
        return RTN;
    end function RANDOM;

begin

    -- Instantiate the Device Under Test (DUT)
    UUT : entity work.ALU(RTL)
        generic map (
            BITS => BITS
        )
        port map (
            RESET  => RESET,
            CLOCK  => CLOCK,
            ENABLE => ENABLE,
            OPCODE => OPCODE,
            DIN    => DIN,
            DOUT   => DOUT,
            FLAGS  => FLAGS
        );

    -- Clock generator process
    CLOCK_PROCESS : process
    begin
        CLOCK <= '0';
        wait for CLK_PERIOD / 2;
        CLOCK <= '1';
        wait for CLK_PERIOD / 2;
    end process CLOCK_PROCESS;

    --------------------------------------------------------------------------
    -- STIMULUS_PROCESS: Generates inputs for the DUT [cite: 271]
    --------------------------------------------------------------------------
    STIMULUS_PROCESS : process
    begin
        -- 1. Apply Reset
        RESET <= '1';
        wait for CLK_PERIOD * 2;
        RESET <= '0';
        wait for CLK_PERIOD;

        -- 2. DIRECTED TESTS (Recommended first!) [cite: 147]
        -- You should write simple tests here as described in steps 1-6
        -- of the project instructions [cite: 151-158].
        -- Example: Test CLC, SEC, LDA
        -- ENABLE <= '1';
        -- OPCODE <= "1111"; -- SEC
        -- wait until rising_edge(CLOCK);
        -- OPCODE <= "1110"; -- CLC
        -- wait until rising_edge(CLOCK);
        -- DIN <= x"AA";
        -- OPCODE <= "1100"; -- LDA
        -- wait until rising_edge(CLOCK);
        -- ENABLE <= '0';
        -- wait for CLK_PERIOD * 5;

        -- 3. CONSTRAINED RANDOM TESTS 
        -- Uncomment this loop after your directed tests pass.
        for i in 1 to 2048 loop -- [cite: 284]
            wait until rising_edge(CLOCK);
            -- Generate random enable, opcode, and data
            ENABLE <= RANDOM(1)(1); -- [cite: 161]
            OPCODE <= RANDOM(OPCODE'length); -- [cite: 285]
            DIN    <= RANDOM(DIN'length); -- [cite: 286]
        end loop;

        -- 4. End simulation
        wait for CLK_PERIOD * 10;
        report "Simulation Complete." severity failure; -- 'failure' stops the simulation
    end process STIMULUS_PROCESS;

    --------------------------------------------------------------------------
    -- CHECKER_PROCESS: Behavioral model and self-checking [cite: 145, 164]
    --------------------------------------------------------------------------
    CHECKER_PROCESS : process
        -- Behavioral model's internal registers [cite: 166]
        variable RESULT : unsigned(BITS downto 0);
        variable A, B   : unsigned(BITS-1 downto 0) := (others => '0');
        variable N, V, C, Z : std_logic := '0';
        
        -- Used to check outputs on the cycle *after* ENABLE is high [cite: 172, 194, 268]
        variable CHECK : std_logic := '0';
    begin
        -- Wait for the clock edge [cite: 175]
        wait until rising_edge(CLOCK);

        -- 1. CHECK outputs from the *previous* clock cycle
        if (CHECK = '1') then -- [cite: 176]
            -- Assertions check if DUT output matches behavioral model [cite: 177-191]
            assert (A = unsigned(DOUT))
                report "ASSERTION FAILED: Incorrect accumulator value" severity error;
            assert (N = FLAGS(3))
                report "ASSERTION FAILED: Incorrect N flag state" severity error;
            assert (V = FLAGS(2))
                report "ASSERTION FAILED: Incorrect V flag state" severity error;
            assert (C = FLAGS(1))
                report "ASSERTION FAILED: Incorrect C flag state" severity error;
            assert (Z = FLAGS(0))
                report "ASSERTION FAILED: Incorrect Z flag state" severity error;
        end if;
        
        -- Store the current ENABLE state to check on the next cycle [cite: 192-194]
        CHECK := ENABLE;

        -- Handle reset for behavioral model
        if RESET = '1' then
            A := (others => '0');
            B := (others => '0');
            N := '0'; V := '0'; C := '0'; Z := '0';
            CHECK := '0';
        -- 2. CALCULATE expected outputs for the *current* clock cycle
        elsif (ENABLE = '1') then -- [cite: 195]
            case OPCODE is
                -- 0000: ADD [cite: 198]
                when "0000" => 
                    if (C = '0') then -- [cite: 199]
                        RESULT := resize(A, BITS+1) + resize(B, BITS+1); -- [cite: 201, 216]
                    else
                        RESULT := resize(A, BITS+1) + resize(B, BITS+1) + 1; -- [cite: 201, 206]
                    end if;
                    -- V flag logic for ADD [cite: 203-208]
                    if (A(BITS-1) /= B(BITS-1)) then V := '0';
                    elsif (B(BITS-1) = '0') then V := RESULT(BITS-1);
                    else V := not RESULT(BITS-1);
                    end if;
                    A := RESULT(BITS-1 downto 0); -- [cite: 213]
                    N := RESULT(BITS-1); -- [cite: 214]
                    C := RESULT(BITS); -- [cite: 215]
                    if (A = 0) then Z := '1'; else Z := '0'; end if; -- [cite: 209-212]

                -- 0001: SUB [cite: 217]
                when "0001" =>
                    if (C = '1') then -- C=1 means no borrow [cite: 218]
                        RESULT := resize(A, BITS+1) - resize(B, BITS+1); -- [cite: 220-222]
                    else -- C=0 means borrow [cite: 263-264]
                        RESULT := resize(A, BITS+1) - resize(B, BITS+1) - 1; -- [cite: 223-225]
                    end if;
                    -- V flag logic for SUB [cite: 227-238]
                    if (A(BITS-1) /= B(BITS-1)) then V := '0';
                    elsif (B(BITS-1) = '1') then V := RESULT(BITS-1);
                    else V := not RESULT(BITS-1);
                    end if;
                    A := RESULT(BITS-1 downto 0); -- [cite: 244]
                    N := RESULT(BITS-1); -- [cite: 245]
                    C := not RESULT(BITS); -- [cite: 246, 265] -- Carry is inverted for SUB
                    if (A = 0) then Z := '1'; else Z := '0'; end if; -- [cite: 240-243]

                -- 0010: INC [cite: 232, 256]
                when "0010" =>
                    RESULT := resize(A, BITS+1) + 1; -- [cite: 247]
                    A := RESULT(BITS-1 downto 0); -- [cite: 252]
                    N := RESULT(BITS-1); -- [cite: 253]
                    C := RESULT(BITS); -- [cite: 254]
                    if (A = 0) then Z := '1'; else Z := '0'; end if; -- [cite: 248-251]

                -- 0011: DEC
                when "0011" =>
                    RESULT := resize(A, BITS+1) - 1;
                    A := RESULT(BITS-1 downto 0);
                    N := RESULT(BITS-1);
                    C := not RESULT(BITS); -- Subtraction, so carry is borrow
                    if (A = 0) then Z := '1'; else Z := '0'; end if;

                -- 0100: CMP
                when "0100" =>
                    -- Same as SUB, but with C='1' (no borrow) and A is not updated [cite: 33, 115]
                    RESULT := resize(A, BITS+1) - resize(B, BITS+1);
                    N := RESULT(BITS-1);
                    C := not RESULT(BITS);
                    if (RESULT(BITS-1 downto 0) = 0) then Z := '1'; else Z := '0'; end if;
                    -- A and V are not updated per table [cite: 30]

                -- 0101: SLL
                when "0101" =>
                    RESULT := A(BITS-2 downto 0) & C & A(BITS-1);
                    A := RESULT(BITS-1 downto 0);
                    C := RESULT(BITS);
                    N := A(BITS-1);
                    if (A = 0) then Z := '1'; else Z := '0'; end if;
                
                -- 0110: SRR
                when "0110" =>
                    RESULT := A(0) & C & A(BITS-1 downto 1);
                    A := RESULT(BITS-1 downto 0);
                    C := RESULT(BITS);
                    N := A(BITS-1);
                    if (A = 0) then Z := '1'; else Z := '0'; end if;
                
                -- 0111: ASR
                when "0111" =>
                    RESULT := A(0) & A(BITS-1) & A(BITS-1 downto 1);
                    A := RESULT(BITS-1 downto 0);
                    C := RESULT(BITS);
                    N := A(BITS-1);
                    if (A = 0) then Z := '1'; else Z := '0'; end if;

                -- 1000: OR
                when "1000" =>
                    A := A or B;
                    N := A(BITS-1);
                    if (A = 0) then Z := '1'; else Z := '0'; end if;

                -- 1001: AND
                when "1001" =>
                    A := A and B;
                    N := A(BITS-1);
                    if (A = 0) then Z := '1'; else Z := '0'; end if;

                -- 1010: XOR
                when "1010" =>
                    A := A xor B;
                    N := A(BITS-1);
                    if (A = 0) then Z := '1'; else Z := '0'; end if;

                -- 1011: NOT
                when "1011" =>
                    A := not A;
                    N := A(BITS-1);
                    if (A = 0) then Z := '1'; else Z := '0'; end if;

                -- 1100: LDA
                when "1100" =>
                    A := unsigned(DIN);
                    N := A(BITS-1);
                    if (A = 0) then Z := '1'; else Z := '0'; end if;

                -- 1101: LDB [cite: 153]
                when "1101" =>
                    B := unsigned(DIN);
                    -- Flags reflect the data loaded into B
                    N := B(BITS-1);
                    if (B = 0) then Z := '1'; else Z := '0'; end if;

                -- 1110: CLC
                when "1110" =>
                    C := '0';

                -- 1111: SEC
                when "1111" =>
                    C := '1';

                -- Opcodes not defined
                    when others =>
                    null; -- [cite: 234]

            end case; -- [cite: 235]
        end if; -- [cite: 236]
    end process CHECKER_PROCESS;

end architecture test;