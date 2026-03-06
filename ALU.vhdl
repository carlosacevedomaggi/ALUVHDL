--------------------------------------------------------------------------------
-- Entity:   ALU
-- Arch:     RTL
-- Carlos Acevedo
-- Description:
-- A generic N-bit Arithmetic Logic Unit (ALU) based on the project
-- specifications. It performs 16 different arithmetic, logical, and
-- shift operations. [cite: 23, 30]
--------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all; -- Required for unsigned arithmetic and resizing [cite: 101]

-- This is the entity declaration provided in the project [cite: 4, 7]
entity ALU is
    generic (
        BITS : natural := 8 -- ALU bit width [cite: 6, 17]
    );
    port (
        RESET : in  std_logic; -- Active high master reset [cite: 8, 18]
        CLOCK : in  std_logic; -- Master clock [cite: 10, 18]
        ENABLE: in  std_logic; -- Clock enable [cite: 12, 14, 19]
        OPCODE: in  std_logic_vector(3 downto 0); -- ALU operation [cite: 14, 20]
        DIN   : in  std_logic_vector(BITS-1 downto 0); -- Data input [cite: 14, 20]
        DOUT  : out std_logic_vector(BITS-1 downto 0); -- Accumulator output [cite: 14, 21]
        FLAGS : out std_logic_vector(3 downto 0)  -- Status flags output (NVCZ) [cite: 15, 16, 22]
    );
end entity ALU;

-- This architecture is named RTL as specified 
architecture RTL of ALU is

    -- Internal registers for Accumulator (A), B register, and flags [cite: 24-26]
    signal A_reg : unsigned(BITS-1 downto 0) := (others => '0');
    signal B_reg : unsigned(BITS-1 downto 0) := (others => '0');
    
    -- Internal flag registers
    signal N_reg : std_logic := '0';
    signal V_reg : std_logic := '0';
    signal C_reg : std_logic := '0';
    signal Z_reg : std_logic := '0';

    -- Internal signals for the concurrent logic block
    signal instruction : integer range 0 to 15;
    signal C_in        : unsigned(BITS downto 0); -- Carry-in for arithmetic
    signal op_result   : unsigned(BITS downto 0); -- Result bus (BITS+1 wide for carry) [cite: 91]

    -- Calculated flag signals (combinational)
    signal N_calc : std_logic;
    signal Z_calc : std_logic;
    signal C_calc : std_logic;
    signal V_calc : std_logic;
    
begin

    -- Convert OPCODE to an integer for the case statements/selects [cite: 74]
    instruction <= to_integer(unsigned(OPCODE));
    
    -- Format the C_reg signal to be used in BITS+1 wide addition
    C_in <= (0 => C_reg, others => '0');

    --------------------------------------------------------------------------
    -- CONCURRENT OPERATIONS BLOCK
    -- This block concurrently calculates the result for ALL operations. [cite: 52]
    -- The clocked processes below will select which result to use.
    -- The result bus (op_result) is BITS+1 wide to capture the carry-out [cite: 91, 93]
    --------------------------------------------------------------------------
    with instruction select
        op_result <= 
            -- 0000: ADD (A = A + B + C) [cite: 107]
            resize(A_reg, BITS+1) + resize(B_reg, BITS+1) + C_in when 0,
            -- 0001: SUB (A = A - B + C = A + not(B) + C) [cite: 108]
            resize(A_reg, BITS+1) + resize(not B_reg, BITS+1) + C_in when 1,
            -- 0010: INC (A = A + 1)
            resize(A_reg, BITS+1) + 1 when 2,
            -- 0011: DEC (A = A - 1)
            resize(A_reg, BITS+1) - 1 when 3,
            -- 0100: CMP (A - B = A + not(B) + 1) [cite: 116]
            resize(A_reg, BITS+1) + resize(not B_reg, BITS+1) + 1 when 4,
            -- 0101: SLL (Shift Left Logical through Carry) [cite: 37-39]
            A_reg(BITS-2 downto 0) & C_reg & A_reg(BITS-1) when 5,
            -- 0110: SRR (Shift Right Rotate through Carry) [cite: 40-42, 95]
            A_reg(0) & C_reg & A_reg(BITS-1 downto 1) when 6,
            -- 0111: ASR (Arithmetic Shift Right) [cite: 43-45]
            A_reg(0) & A_reg(BITS-1) & A_reg(BITS-1 downto 1) when 7,
            -- 1000: OR (A = A | B)
            resize(A_reg or B_reg, BITS+1) when 8,
            -- 1001: AND (A = A & B)
            resize(A_reg and B_reg, BITS+1) when 9,
            -- 1010: XOR (A = A ^ B)
            resize(A_reg xor B_reg, BITS+1) when 10,
            -- 1011: NOT (A = ~A)
            resize(not A_reg, BITS+1) when 11,
            -- 1100: LDA (A = DIN)
            resize(unsigned(DIN), BITS+1) when 12,
            -- For LDB, CLC, SEC, the A_reg is not modified.
            -- We just pass A_reg through.
            resize(A_reg, BITS+1) when others; -- 13, 14, 15

    --------------------------------------------------------------------------
    -- CONCURRENT FLAG CALCULATION BLOCK
    -- This block calculates the potential new values for all flags.
    -- The FLAG_PROCESS will decide which flags to update. [cite: 104]
    --------------------------------------------------------------------------
    
    -- N (Negative) Flag: Set if MSB of result is 1 [cite: 48]
    N_calc <= op_result(BITS-1);

    -- Z (Zero) Flag: Set if result (excluding carry) is all zeros [cite: 48]
    Z_calc <= '1' when op_result(BITS-1 downto 0) = to_unsigned(0, BITS) else '0';

    -- C (Carry) Flag: Set if carry-out (MSB of BITS+1 result) is 1 [cite: 93]
    C_calc <= op_result(BITS);

    -- V (Overflow) Flag: Logic based on Hint #3 [cite: 120-133]
    V_FLAG_CALC : process(A_reg, B_reg, op_result, instruction, V_reg)
    begin
        -- Default: holds its value unless updated for ADD/SUB/CMP
        V_calc <= V_reg;

        if instruction = 0 then -- ADD
            if (A_reg(BITS-1)='0' and B_reg(BITS-1)='0') then
                V_calc <= op_result(BITS-1);
            elsif (A_reg(BITS-1)='1' and B_reg(BITS-1)='1') then
                V_calc <= not op_result(BITS-1);
            else
                V_calc <= '0';
            end if;
        elsif (instruction = 1 or instruction = 4) then -- SUB/CMP
            if (A_reg(BITS-1)='0' and B_reg(BITS-1)='1') then
                V_calc <= op_result(BITS-1);
            elsif (A_reg(BITS-1)='1' and B_reg(BITS-1)='0') then
                V_calc <= not op_result(BITS-1);
            else
                V_calc <= '0';
            end if;
        end if;
    end process V_FLAG_CALC;

    --------------------------------------------------------------------------
    -- REGISTER_PROCESS: Handles A and B registers [cite: 53, 57, 76]
    --------------------------------------------------------------------------
    REGISTER_PROCESS : process(RESET, CLOCK)
    begin
        if RESET = '1' then
            A_reg <= (others => '0');
            B_reg <= (others => '0');
        elsif rising_edge(CLOCK) then
            if ENABLE = '1' then
                case instruction is
                    -- Opcodes that update the A (Accumulator) register [cite: 25, 78]
                    when 0 | 1 | 2 | 3 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 =>
                        A_reg <= op_result(BITS-1 downto 0);

                    -- 1101: LDB (B = DIN) [cite: 27]
                    when 13 =>
                        B_reg <= unsigned(DIN);
                        
                    -- 0100: CMP - No register update [cite: 33]
                    -- 1110: CLC - No register update
                    -- 1111: SEC - No register update
                    when 4 | 14 | 15 =>
                        null;

                    when others =>
                        null;
                end case;
            end if;
        end if;
    end process REGISTER_PROCESS;

    --------------------------------------------------------------------------
    -- FLAG_PROCESS: Handles N, V, C, and Z flag registers [cite: 53, 62, 82]
    --------------------------------------------------------------------------
    FLAG_PROCESS : process(RESET, CLOCK)
    begin
        if RESET = '1' then
            N_reg <= '0';
            V_reg <= '0';
            C_reg <= '0';
            Z_reg <= '0';
        elsif rising_edge(CLOCK) then
            if ENABLE = '1' then
                -- Update flags based on the operation table [cite: 30, 83]
                case instruction is
                    -- 0000 (ADD), 0001 (SUB): Update NVCZ
                    when 0 | 1 =>
                        N_reg <= N_calc;
                        V_reg <= V_calc;
                        C_reg <= C_calc;
                        Z_reg <= Z_calc;
                        
                    -- 0010 (INC), 0011 (DEC), 0100 (CMP)
                    -- 0101 (SLL), 0110 (SRR), 0111 (ASR): Update NCZ
                    when 2 | 3 | 4 | 5 | 6 | 7 =>
                        N_reg <= N_calc;
                        C_reg <= C_calc;
                        Z_reg <= Z_calc;

                    -- 1000 (OR), 1001 (AND), 1010 (XOR), 1011 (NOT)
                    -- 1100 (LDA), 1101 (LDB): Update NZ
                    when 8 | 9 | 10 | 11 | 12 =>
                        N_reg <= N_calc;
                        Z_reg <= Z_calc;
                    
                    when 13 => -- LDB (Special case for NZ)
                        N_reg <= DIN(BITS-1);
                        if unsigned(DIN) = to_unsigned(0, BITS) then
                            Z_reg <= '1';
                        else
                            Z_reg <= '0';
                        end if;

                    -- 1110 (CLC): Update C
                    when 14 =>
                        C_reg <= '0';

                    -- 1111 (SEC): Update C
                    when 15 =>
                        C_reg <= '1';
                        
                    when others =>
                        null;
                end case;
            end if;
        end if;
    end process FLAG_PROCESS;

    --------------------------------------------------------------------------
    -- OUTPUT ASSIGNMENTS
    --------------------------------------------------------------------------
    
    -- DOUT is always driven by the A (Accumulator) register [cite: 25]
    DOUT <= std_logic_vector(A_reg);

    -- FLAGS output is concatenation of the four flag registers [cite: 22, 46]
    FLAGS <= N_reg & V_reg & C_reg & Z_reg;

end architecture RTL;