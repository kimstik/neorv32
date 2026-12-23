-- CPU-only Zcmp checks. All ROMs end with explicit register readbacks so that
-- results do not depend on the number or ordering of successful micro-ops.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.neorv32_package.all;

entity probe is
  generic (scenario : string := "step_push");
end entity;

architecture tb of probe is
  subtype word_t is std_ulogic_vector(31 downto 0);
  constant irq      : boolean := scenario(1 to 4) = "irq_";
  signal msi : std_ulogic := '0';
  constant stepping : boolean := scenario(1 to 4) = "step" or scenario(1 to 4) = "trig";
  constant trigger  : boolean := scenario(1 to 4) = "trig";
  constant counting : boolean := scenario(1 to 4) = "cnt_";
  constant fault    : boolean := scenario = "step_fault" or scenario = "cnt_fault";
  constant isp      : boolean := scenario = "step_popret" or scenario = "step_popretz" or scenario = "trig_popret" or scenario = "cnt_popret" or scenario = "cnt_popretz";
  constant dbl      : boolean := scenario = "step_mvsa01" or scenario = "step_mva01s" or scenario = "cnt_mvsa01" or scenario = "cnt_mva01s" or scenario = "trig_mvsa01" or scenario = "cnt_dbl" or scenario = "step_before";
  constant push     : boolean := scenario = "trig_push" or scenario = "step_push" or scenario = "cnt_push";
  function test return word_t is
  begin
      if scenario = "cnt_push" or scenario = "step_push" or scenario = "trig_push" then return x"0001b852"; end if;
      if scenario = "cnt_pop" or scenario = "step_pop" then return x"0001ba52"; end if;
      if scenario = "cnt_popret" or scenario = "step_popret" or scenario = "trig_popret" then return x"0001be52"; end if;
      if scenario = "cnt_popretz" or scenario = "step_popretz" or scenario = "step_fault" or scenario = "cnt_fault" then return x"0001bc52"; end if;
      if scenario = "cnt_mva01s" or scenario = "step_mva01s" then return x"0001ac66"; end if;
      if scenario = "cnt_mvsa01" or scenario = "step_mvsa01" or scenario = "trig_mvsa01" then return x"0001ac26"; end if;
      if scenario = "cnt_dbl" then return x"ac66ac26"; end if;
      if scenario = "step_before" then return x"ac260001"; end if;
      return x"00000000";
  end function;
  constant read_sp  : word_t := x"00010693"; -- mv a3,sp
  constant spin     : word_t := x"0000006f"; -- j .
  signal clk, rstn, halt : std_ulogic := '0';
  signal ir, dr : bus_req_t;
  signal ip, dp : bus_rsp_t := rsp_terminate_c;
  signal trace  : trace_port_t;

  function rom(pc : natural) return word_t is
  begin
    if irq then
      case pc is
        when 0 => return x"10000113"; -- li sp,256
        when 4 => return x"08000293"; -- li t0,128
        when 8 => return x"30529073"; -- csrw mtvec,t0
        when 12 => return x"30445073"; -- csrwi mie,8
        when 16 => return x"30046073"; -- csrsi mstatus,8
        when 20 => if scenario = "irq_push" then return x"0001b8f2"; else return x"0001bc52"; end if;
        when 128 => return x"34102573"; -- csrr a0,mepc
        when 132 => return x"342025f3"; -- csrr a1,mcause
        when 136 => return x"b0202673"; -- csrr a2,minstret
        when 140 => return read_sp;
        when others => return spin;
      end case;
    elsif stepping then
      case pc is
        when 64 => return test;
        when 256 => return x"7b102573"; -- csrr a0,dpc
        when 260 => return x"7b0025f3"; -- csrr a1,dcsr
        when 264 => return x"34102673"; -- csrr a2,mepc
        when 268 => return x"34202773"; -- csrr a4,mcause
        when 272 => return read_sp;
        when 276 => return x"10000113"; -- li sp,256
        when 280 => return x"01100093"; -- li ra,17
        when 284 => return x"02200413"; -- li s0,34
        when 288 => return x"08000293"; -- li t0,128
        when 292 => return x"30529073"; -- csrw mtvec,t0
        when 296 => return x"04000293"; -- li t0,64
        when 300 => return x"7b129073"; -- csrw dpc,t0
        when 304 => return x"7a229073"; -- csrw tdata2,t0
        when 308 => if trigger then return x"7a125073"; else return x"7b026073"; end if; -- tdata1.execute or dcsr.step
        when 312 => return x"7b200073"; -- dret
        when others => return spin;
      end case;
    else
      case pc is
        when 0 => return x"10000113"; -- li sp,256
        when 4 => return x"08000293"; -- li t0,128
        when 8 => return x"30529073"; -- csrw mtvec,t0
        when 12 => return x"32325073"; -- csrwi mhpmevent3,4 (CI)
        when 16 => return test;
        when 20 | 128 => return x"b0302573"; -- csrr a0,mhpmcounter3
        when 24 | 132 => return x"b02025f3"; -- csrr a1,minstret
        when 28 | 136 => return read_sp;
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
      RISCV_ISA_Zcmp => true, RISCV_ISA_Sdtrig => true, NUM_HW_TRIGGERS => 1,
      RISCV_ISA_Zicntr => true, RISCV_ISA_Zihpm => true, HPM_NUM_CNTS => 1, HPM_CNT_WIDTH => 32,
      DEBUG_PARK_ADDR => x"00000100", DEBUG_EXC_ADDR => x"00000100"
    )
    port map (
      clk_i => clk, rstn_i => rstn, mtime_i => (others => '0'), trace_o => trace, sleep_o => open,
      msi_i => msi, mei_i => '0', mti_i => '0', firq_i => (others => '0'), dbi_i => halt,
      fenced_i => '1', ic_miss_i => '0', dc_miss_i => '0',
      ibus_req_o => ir, ibus_rsp_i => ip, dbus_req_o => dr, dbus_rsp_i => dp
    );

  monitor: process(clk)
    variable a0, a1, a2, a4 : word_t := (others => 'X');
    variable accesses : natural := 0;
    variable resumed, failed : boolean := false;

    procedure check(ok : boolean; msg : string) is
    begin
      if not ok then
        report msg severity warning;
        failed := true;
      end if;
    end procedure;

    procedure expect(name : string; actual : word_t; expected : natural) is
    begin
      check(actual = std_ulogic_vector(to_unsigned(expected,32)), name & "=0x" & to_hstring(actual) & " expected " & natural'image(expected));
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
        if irq and (scenario = "irq_push" or accesses = 2) then msi <= '1'; end if;
        if scenario = "irq_fault" and accesses = 2 then dp.err <= '1'; end if;
        if not push then if irq then dp.data <= x"00000060"; else dp.data <= x"00000080"; end if; end if;
        if fault and accesses = 2 then dp.err <= '1'; end if;
      end if;
      if trace.valid = '1' then
        if trace.cmd32 = x"7b200073" then resumed := true; end if;
        if resumed and fault then check(trace.pc_rdata /= x"00000080", "handler ran before step"); end if;
        case trace.rd_addr is
          when "01010" => a0 := trace.rd_wdata;
          when "01011" => a1 := trace.rd_wdata;
          when "01100" => a2 := trace.rd_wdata;
          when "01110" => a4 := trace.rd_wdata;
          when "01101" =>
            if irq then
              expect("mepc", a0, sel_natural_f(scenario = "irq_popretz",96,20));
              if scenario = "irq_fault" then expect("mcause", a1, 5); else check(a1 = x"80000003", "bad IRQ cause"); end if;
              expect("minstret", a2, sel_natural_f(scenario = "irq_popretz",8,7));
              check(accesses > 0 and accesses < 13, "Unexpected number of accesses");
              expect("sp", trace.rd_wdata, sel_natural_f(scenario = "irq_popretz",272,256));
              assert not failed report scenario & " mismatch" severity failure;
              report "PASS " & scenario;
              std.env.finish;
            elsif stepping and not resumed then
              check(a1(8 downto 6) = "011", "Expected external halt");
            else
              if stepping then
                if trigger then check(a1(8 downto 6) = "010", "Expected trigger");
                else check(a1(8 downto 6) = "100", "Expected step"); end if;
                expect("dpc", a0, sel_natural_f(isp or fault, 128, 66));
                if fault then expect("mepc", a2, 64); expect("mcause", a4, 5); end if;
              else
                expect("HPM.CI", a0, sel_natural_f(fault,0,sel_natural_f(isp,1,2)));
                expect("minstret", a1, sel_natural_f(fault,5,sel_natural_f(isp,6,7)));
              end if;
              check(accesses = sel_natural_f(dbl,0,2), "Unexpected access count: " & natural'image(accesses));
              expect("sp", trace.rd_wdata, sel_natural_f(fault or dbl,256,sel_natural_f(push,240,272)));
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
