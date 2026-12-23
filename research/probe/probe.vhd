-- CPU-only Zcmp checks. All ROMs end with explicit register readbacks so that
-- results do not depend on the number or ordering of successful micro-ops.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.neorv32_package.all;

entity probe is
  generic (scenario : string := "push");
end entity;

architecture tb of probe is
  subtype word_t is std_ulogic_vector(31 downto 0);
  constant stepping : boolean := scenario = "step_nop" or scenario = "step_push";
  constant faulting : boolean := scenario = "fault_lw" or scenario = "fault_popret" or scenario = "fault_push";
  constant slots    : natural := sel_natural_f(scenario = "count_push13", 13, 2);
  constant push2    : word_t := x"0001b852"; -- cm.push {ra,s0},-16; c.nop
  constant nops     : word_t := x"00010001"; -- c.nop; c.nop
  constant read_sp  : word_t := x"00010693"; -- mv a3,sp
  constant spin     : word_t := x"0000006f"; -- j .
  signal clk, rstn, halt : std_ulogic := '0';
  signal ir, dr : bus_req_t;
  signal ip, dp : bus_rsp_t := rsp_terminate_c;
  signal trace  : trace_port_t;

  function rom(pc : natural) return word_t is
    variable readback : natural := 20;
  begin
    case pc is
      when 0 => return x"10000113"; -- li sp,256
      when 4 => return x"01100093"; -- li ra,17
      when 8 => return x"02200413"; -- li s0,34
      when others => null;
    end case;
    if stepping then
      case pc is
        when 12 => return spin;        -- wait for external halt
        when 64 =>
          if scenario = "step_nop" then return nops; else return push2; end if;
        -- Same debug ROM for external halt and single-step re-entry.
        when 256 => return x"7b102573"; -- csrr a0,dpc
        when 260 => return x"7b0025f3"; -- csrr a1,dcsr
        when 264 => return read_sp;
        when 268 => return x"10000113"; -- li sp,256
        when 272 => return x"01100093"; -- li ra,17
        when 276 => return x"02200413"; -- li s0,34
        when 280 => return x"04000293"; -- li t0,64
        when 284 => return x"7b129073"; -- csrw dpc,t0
        when 288 => return x"7b026073"; -- csrsi dcsr,4 (step)
        when 292 => return x"7b200073"; -- dret
        when others => return spin;
      end case;
    elsif faulting then
      case pc is
        when 12 => return x"08000293"; -- li t0,128
        when 16 => return x"30529073"; -- csrw mtvec,t0
        when 20 =>
          if scenario = "fault_lw" then return x"00c12083"; -- lw ra,12(sp)
          elsif scenario = "fault_popret" then return x"0001be42"; -- cm.popret {ra},16; c.nop
          else return push2; end if;
        when 128 => return x"34102573"; -- csrr a0,mepc
        when 132 => return x"342025f3"; -- csrr a1,mcause
        when 136 => return x"34302673"; -- csrr a2,mtval
        when 140 => return x"00008713"; -- mv a4,ra
        when 144 => return read_sp;
        when others => return spin;
      end case;
    elsif scenario = "redirect_move" then
      case pc is
        when 12 => return x"47854585"; -- li a1,1; li a5,1
        when 16 => return x"aceae79d"; -- bnez a5,62; cm.mva01s s1,s2 (must be flushed)
        when 60 => return x"15fd0001"; -- c.nop; addi a1,a1,-1
        when 64 => return read_sp;
        when others => return nops;
      end case;
    elsif scenario = "push" then
      case pc is
        when 12 => return x"b8520001"; -- c.nop; cm.push {ra,s0},-16
        when 16 => return read_sp;
        when others => return spin;
      end case;
    else
      if scenario = "count_sw" then readback := 28; end if;
      if pc = readback then return x"b0302573"; end if;     -- csrr a0,mhpmcounter3
      if pc = readback+4 then return x"b02025f3"; end if;   -- csrr a1,minstret
      if pc = readback+8 then return read_sp; end if;
      case pc is
        when 12 => return x"32325073"; -- csrwi mhpmevent3,4 (CI)
        when 16 =>
          if scenario = "count_nop" then return nops;
          elsif scenario = "count_sw" then return x"fe112c23"; -- sw ra,-8(sp)
          elsif scenario = "count_push13" then return x"0001b8f2"; -- cm.push {ra,s0-s11},-64; c.nop
          else return push2; end if;
        when 20 => return x"fe812e23"; -- sw s0,-4(sp)
        when 24 => return x"ff010113"; -- addi sp,sp,-16
        when others => return spin;
      end case;
    end if;
  end function;
begin
  clk <= not clk after 5 ns;
  rstn <= '1' after 22 ns;
  halt <= '1' after 30 ns, '0' after 50 ns when stepping else '0';
  watchdog: process
  begin
    wait for 5 us;
    report "Timeout waiting for readback in " & scenario severity failure;
  end process;

  dut: entity work.neorv32_cpu
    generic map (
      RISCV_ISA_C => true, RISCV_ISA_Sdext => true, TRACE_PORT_EN => true,
      RISCV_ISA_Zcmp => true,
      RISCV_ISA_Zicntr => true, RISCV_ISA_Zihpm => true, HPM_NUM_CNTS => 1, HPM_CNT_WIDTH => 32,
      DEBUG_PARK_ADDR => x"00000100", DEBUG_EXC_ADDR => x"00000100"
    )
    port map (
      clk_i => clk, rstn_i => rstn, mtime_i => (others => '0'), trace_o => trace, sleep_o => open,
      msi_i => '0', mei_i => '0', mti_i => '0', firq_i => (others => '0'), dbi_i => halt,
      fenced_i => '1', ic_miss_i => '0', dc_miss_i => '0',
      ibus_req_o => ir, ibus_rsp_i => ip, dbus_req_o => dr, dbus_rsp_i => dp
    );

  monitor: process(clk)
    variable a0, a1, a2, a4, fault_addr : word_t := (others => 'X');
    variable accesses, traps : natural := 0;
    variable resumed, failed : boolean := false;
    variable seen : std_ulogic_vector(slots-1 downto 0) := (others => '0');
    variable slot : natural;

    procedure check(ok : boolean; msg : string) is
    begin
      if not ok then
        report msg severity warning;
        failed := true;
      end if;
    end procedure;

    procedure expect(name : string; actual : word_t; expected : natural) is
    begin
      check(actual = std_ulogic_vector(to_unsigned(expected, 32)), name & "=0x" & to_hstring(actual) & " expected 0x" & to_hstring(to_unsigned(expected, 32)));
    end procedure;
  begin
    if rising_edge(clk) then
      ip <= rsp_terminate_c;
      dp <= rsp_terminate_c;
      if ir.stb = '1' then
        ip.ack <= '1';
        ip.data <= rom(to_integer(unsigned(ir.addr)));
      end if;
      if dr.stb = '1' then
        accesses := accesses+1;
        dp.ack <= '1';
        if scenario = "fault_lw" or scenario = "fault_popret" then
          check(dr.rw = '0', "Expected a load");
          expect("load address", dr.addr, 268);
        else
          check(dr.rw = '1' and dr.ben = "1111", "Expected a word store");
          -- The ISA specifies stack contents, not transfer order.
          slot := 63 - to_integer(unsigned(dr.addr(7 downto 2)));
          if slot < slots then
            expect("store address", dr.addr, 252-4*slot);
            check(seen(slot) = '0', "Repeated store");
            seen(slot) := '1';
            if slot = slots-1 then
              expect("saved ra", dr.data, 17);
            elsif slot = slots-2 then
              expect("saved s0", dr.data, 34);
            end if;
          else
            check(false, "Unexpected store at 0x" & to_hstring(dr.addr));
          end if;
        end if;
        if faulting and (scenario /= "fault_push" or accesses = 2) then
          dp.err <= '1';
          fault_addr := dr.addr;
        end if;
      end if;

      if trace.valid = '1' then
        if not faulting and not stepping then
          check(trace.trap = '0', "Unexpected trap at 0x" & to_hstring(trace.pc_rdata));
        end if;
        if trace.cmd32 = x"7b200073" then resumed := true; end if;
        if faulting and trace.trap = '1' then
          traps := traps+1;
          expect("trap PC", trace.pc_rdata, 20);
          report "Trap: pc=0x" & to_hstring(trace.pc_rdata) & " cmd=0x" & to_hstring(trace.cmd32);
        end if;
        case trace.rd_addr is
          when "01010" => a0 := trace.rd_wdata;
          when "01011" => a1 := trace.rd_wdata;
          when "01100" => a2 := trace.rd_wdata;
          when "01110" => a4 := trace.rd_wdata;
          when "01101" => -- mv a3,sp ends each readback sequence
            check(trace.cmd32 = read_sp, "Expected mv a3,sp");
            if stepping and not resumed then
              check(a1(8 downto 6) = "011", "Expected external halt");
              a0 := (others => 'X');
              a1 := (others => 'X');
            else
              if stepping then
                check(trace.debug = '1' and a1(8 downto 6) = "100", "Expected single-step re-entry");
                expect("dpc", a0, 66);
              elsif faulting then
                report "mepc=0x" & to_hstring(a0) & " mcause=0x" & to_hstring(a1) & " mtval=0x" & to_hstring(a2) & " sp=0x" & to_hstring(trace.rd_wdata);
                expect("mepc", a0, 20);
                expect("mcause", a1, sel_natural_f(scenario = "fault_push", 7, 5));
                check(not is_x(fault_addr) and a2 = fault_addr, "mtval=0x" & to_hstring(a2) & " expected 0x" & to_hstring(fault_addr));
                expect("ra", a4, 17);
                check(traps = 1, "Expected one exception trace, got " & natural'image(traps));
              elsif scenario = "redirect_move" then
                expect("a1", a1, 0);
                expect("target successor", trace.pc_rdata, 64);
              elsif scenario /= "push" then
                -- Four setup instructions, two compressed (or three scalar), then csrr a0.
                expect("HPM.CI", a0, sel_natural_f(scenario = "count_sw", 0, 2));
                expect("minstret", a1, sel_natural_f(scenario = "count_sw", 8, 7));
              end if;
              if scenario = "step_nop" or scenario = "count_nop" or scenario = "redirect_move" then
                check(accesses = 0, "Unexpected data access");
                expect("sp", trace.rd_wdata, 256);
              elsif faulting then
                check(accesses = sel_natural_f(scenario = "fault_push", 2, 1), "Unexpected access count: " & natural'image(accesses));
                expect("sp", trace.rd_wdata, 256);
              else
                check(accesses = slots, "Unexpected store count: " & natural'image(accesses));
                expect("sp", trace.rd_wdata, sel_natural_f(slots = 13, 192, 240));
              end if;
              assert not failed report scenario & " mismatch" severity failure;
              report "PASS " & scenario;
              std.env.finish;
            end if;
          when others => null;
        end case;
      end if;
    end if;
  end process;
end architecture;
