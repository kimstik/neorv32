-- ================================================================================ --
-- NEORV32 CPU - Zcmp Micro-Op Sequencer                                            --
-- -------------------------------------------------------------------------------- --
-- The NEORV32 RISC-V Processor - https://github.com/stnolting/neorv32              --
-- Copyright (c) NEORV32 contributors.                                              --
-- Copyright (c) 2020 - 2024 Stephan Nolting. All rights reserved.                  --
-- Licensed under the BSD-3-Clause license, see LICENSE for details.                --
-- SPDX-License-Identifier: BSD-3-Clause                                            --
-- ================================================================================ --

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library neorv32;
use neorv32.neorv32_package.all;

entity neorv32_cpu_zcmp is
  port (
    clk_i             : in  std_logic;
    rstn_i            : in  std_logic;
    zcmp_detect       : in  std_logic;
    ctrl_i            : in  ctrl_bus_t;
    fetch_restart     : in  std_logic;
    zcmp_instr_reg    : in  std_ulogic_vector(15 downto 0);
    ipb_avail         : in  std_ulogic_vector(1 downto 0);
    zcmp_op           : in  zcmp_op_t;
    frontend_bus_zcmp : out if_bus_t;
    zcmp_in_uop_seq   : out std_logic
  );
end entity;

architecture neorv32_cpu_zcmp_rtl of neorv32_cpu_zcmp is

  type uop_state_t is (S_IDLE, S_STACK, S_POPRET, S_POPRETZ, S_MOVE_1, S_MOVE_2, S_ABORT);
  signal uop_state_reg, uop_state_nxt : uop_state_t;
  constant adjust_sp_c : natural := 15; -- counter value after the last load/store
  signal uop_ctr, uop_ctr_nxt : natural range 0 to adjust_sp_c;

  -- stack operations --
  subtype reg_t is std_ulogic_vector(4 downto 0);
  constant sp_c : reg_t := "00010";
  constant ra_c : reg_t := "00001";
  signal rlist, num_regs : natural range 0 to 15;
  signal stack_base      : natural range 0 to 64;
  signal stack_adj       : natural range 0 to 112;
  signal stack_reg       : reg_t;
  signal stack_instr, adjust_instr : std_ulogic_vector(31 downto 0);

  -- ADDI also implements register moves and clearing a0 --
  function addi_f(rd, rs1 : reg_t; imm : integer) return std_ulogic_vector is
  begin
    return std_ulogic_vector(to_signed(imm, 12)) & rs1 & funct3_sadd_c & rd & opcode_alui_c;
  end function;

  -- double moves address s0/s1 (x8/x9) and s2-s7 (x18-x23) --
  function sreg_f(sel : std_ulogic_vector(2 downto 0)) return reg_t is
  begin
    if (sel(2 downto 1) = "00") then
      return "01" & sel;
    else
      return "10" & sel;
    end if;
  end function;

begin

  -- Stack Frame ----------------------------------------------------------------------------
  -- -------------------------------------------------------------------------------------------
  rlist    <= to_integer(unsigned(zcmp_instr_reg(7 downto 4)));
  num_regs <= 13 when (rlist = 15) else rlist - 3 when (rlist >= 4) else 0;

  -- round up to 16 bytes, then add spimm; rlist = 15 includes both s10 and s11 --
  stack_base <= 64 when (rlist = 15) else 48 when (rlist >= 12) else 32 when (rlist >= 8) else 16;
  stack_adj  <= stack_base + 16 * to_integer(unsigned(zcmp_instr_reg(3 downto 2)));

  stack_reg <= ra_c    when (uop_ctr = 0) else -- ra
               "01000" when (uop_ctr = 1) else -- s0
               "01001" when (uop_ctr = 2) else -- s1
               std_ulogic_vector(to_unsigned(uop_ctr + 15, 5)); -- s2-s11

  -- sp is updated after the last memory access --
  stack_uop: process(zcmp_op, uop_ctr, num_regs, stack_adj, stack_reg)
    variable offset_v : std_ulogic_vector(11 downto 0);
  begin
    if (zcmp_op = ZCMP_OP_PUSH) then
      offset_v := std_ulogic_vector(to_signed(4 * (uop_ctr - num_regs), 12));
      stack_instr  <= offset_v(11 downto 5) & stack_reg & sp_c & funct3_sw_c & offset_v(4 downto 0) & opcode_store_c;
      adjust_instr <= addi_f(sp_c, sp_c, -stack_adj);
    else
      offset_v := std_ulogic_vector(to_signed(4 * (uop_ctr - num_regs) + stack_adj, 12));
      stack_instr  <= offset_v & sp_c & funct3_lw_c & stack_reg & opcode_load_c;
      adjust_instr <= addi_f(sp_c, sp_c, stack_adj);
    end if;
  end process;

  -- Micro-Op Issue -------------------------------------------------------------------------
  -- -------------------------------------------------------------------------------------------
  uop_fsm_sync: process(rstn_i, clk_i)
  begin
    if (rstn_i = '0') then
      uop_ctr       <= 0;
      uop_state_reg <= S_IDLE;
    elsif rising_edge(clk_i) then
      uop_ctr       <= uop_ctr_nxt;
      uop_state_reg <= uop_state_nxt;
    end if;
  end process;

  uop_fsm_comb: process(uop_state_reg, uop_ctr, ctrl_i, zcmp_detect, zcmp_op, zcmp_instr_reg, ipb_avail,
                        fetch_restart, num_regs, stack_instr, adjust_instr)
    variable active_v, abort_v : std_ulogic;
    variable areg_v, sreg_v : reg_t;
  begin
    uop_ctr_nxt   <= uop_ctr;
    uop_state_nxt <= uop_state_reg;
    active_v := '1';
    abort_v  := '0';
    frontend_bus_zcmp.compr <= '1';
    frontend_bus_zcmp.fault <= '0';
    frontend_bus_zcmp.i32   <= (others => '0');
    frontend_bus_zcmp.i16   <= (others => '0');
    frontend_bus_zcmp.zcmp_atomic_tail <= '0';
    frontend_bus_zcmp.zcmp_start       <= '0';

    case uop_state_reg is

      when S_IDLE | S_ABORT => -- after a flush, wait for the IPB to refill
        active_v := '0';
        if (uop_state_reg = S_IDLE) or (ipb_avail /= "00") then
          uop_state_nxt <= S_IDLE;
          if (zcmp_detect = '1') then
            case zcmp_op is
              when ZCMP_OP_MVSA01 | ZCMP_OP_MVA01S => uop_state_nxt <= S_MOVE_1;
              when ZCMP_OP_NONE => null;
              when others => uop_state_nxt <= S_STACK;
            end case;
          end if;
        end if;

      when S_STACK =>
        abort_v := fetch_restart or ctrl_i.cpu_trap;
        if (uop_ctr = adjust_sp_c) then
          frontend_bus_zcmp.i32 <= adjust_instr;
          if (ctrl_i.if_ready = '1') then
            uop_ctr_nxt <= 0;
            case zcmp_op is
              when ZCMP_OP_POPRET =>
                frontend_bus_zcmp.zcmp_atomic_tail <= '1';
                uop_state_nxt <= S_POPRET;
              when ZCMP_OP_POPRETZ =>
                frontend_bus_zcmp.zcmp_atomic_tail <= '1';
                uop_state_nxt <= S_POPRETZ;
              when others => uop_state_nxt <= S_IDLE;
            end case;
          end if;
        else
          frontend_bus_zcmp.i32 <= stack_instr;
          if (ctrl_i.if_ready = '1') then
            uop_ctr_nxt <= sel_natural_f(uop_ctr + 1 = num_regs, adjust_sp_c, uop_ctr + 1);
          end if;
        end if;

      when S_POPRETZ => -- li a0, 0
        frontend_bus_zcmp.zcmp_atomic_tail <= '1';
        frontend_bus_zcmp.i32 <= addi_f("01010", "00000", 0);
        if (ctrl_i.if_ready = '1') then
          uop_state_nxt <= S_POPRET;
        end if;

      when S_POPRET => -- jalr x0, 0(ra)
        frontend_bus_zcmp.zcmp_atomic_tail <= '1';
        frontend_bus_zcmp.i32 <= x"000" & ra_c & "000" & "00000" & opcode_jalr_c;
        if (ctrl_i.if_ready = '1') then
          uop_state_nxt <= S_IDLE;
        end if;

      when S_MOVE_1 | S_MOVE_2 =>
        abort_v := fetch_restart;
        frontend_bus_zcmp.zcmp_atomic_tail <= '1';
        if (uop_state_reg = S_MOVE_1) then
          areg_v := "01010"; -- a0
          sreg_v := sreg_f(zcmp_instr_reg(9 downto 7));
          if (ctrl_i.if_ready = '1') then
            uop_state_nxt <= S_MOVE_2;
          end if;
        else
          areg_v := "01011"; -- a1
          sreg_v := sreg_f(zcmp_instr_reg(4 downto 2));
          if (ctrl_i.if_ready = '1') then
            uop_state_nxt <= S_IDLE;
          end if;
        end if;
        case zcmp_op is
          when ZCMP_OP_MVA01S => frontend_bus_zcmp.i32 <= addi_f(areg_v, sreg_v, 0);
          when ZCMP_OP_MVSA01 => frontend_bus_zcmp.i32 <= addi_f(sreg_v, areg_v, 0);
          when others => null;
        end case;

    end case;

    -- A previous branch can restart fetch while a micro-op is ready. Flush takes priority.
    if (abort_v = '1') then
      uop_state_nxt <= S_ABORT;
      uop_ctr_nxt   <= 0;
      active_v := '0';
      frontend_bus_zcmp.i32 <= (others => '0');
      frontend_bus_zcmp.zcmp_atomic_tail <= '0';
    end if;

    frontend_bus_zcmp.valid           <= active_v;
    frontend_bus_zcmp.zcmp_in_uop_seq <= active_v;
    zcmp_in_uop_seq                   <= active_v;
  end process;

end architecture;
