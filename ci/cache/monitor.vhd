-- Run from external ROM with internal DMEM and uncached MMIO on XBUS.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.neorv32_package.all;

entity cache_tb is
  generic (
    IMAGE_HEX  : string;
    HW_ZCMP    : boolean := false;
    ICACHE     : boolean := false;
    DCACHE     : boolean := false;
    MAX_CYCLES : positive := 100000
  );
end entity;

architecture sim of cache_tb is
  signal clk, rstn, mmio_ack : std_ulogic := '0';
  signal req, rom_req : xbus_req_t;
  signal rom_rsp : xbus_rsp_t;
  type counts_t is record
    cycles, ifetch, dload : natural;
  end record;

  function stats(c : counts_t) return string is
  begin
    return "cycles=" & natural'image(c.cycles) & " xbus_i=" & natural'image(c.ifetch) & " xbus_d=" & natural'image(c.dload);
  end function;
begin
  clk <= not clk after 5 ns;
  rstn <= '1' after 100 ns;

  soc: entity work.neorv32_top
  generic map (
    CLOCK_FREQUENCY   => 100000000,
    BOOT_MODE_SELECT  => 1,
    BOOT_ADDR_CUSTOM  => x"00000000",
    RISCV_ISA_M       => true,
    RISCV_ISA_C       => true,
`if HAS_ZCMP = "1" then
    RISCV_ISA_Zcmp    => HW_ZCMP,
`end if
    IMEM_EN           => false,
    DMEM_EN           => true,
    DMEM_SIZE         => 65536,
    XBUS_EN           => true,
    ICACHE_EN         => ICACHE,
    DCACHE_EN         => DCACHE,
    ICACHE_NUM_BLOCKS => 64,
    DCACHE_NUM_BLOCKS => 32,
    CACHE_BLOCK_SIZE  => 32,
    CACHE_BURSTS_EN   => true,
    CACHE_UC_BASE     => x"f0000000"
  )
  port map (
    clk_i      => clk,
    rstn_i     => rstn,
    xbus_adr_o => req.addr,
    xbus_dat_o => req.data,
    xbus_cti_o => req.cti,
    xbus_tag_o => req.tag,
    xbus_we_o  => req.we,
    xbus_sel_o => req.sel,
    xbus_stb_o => req.stb,
    xbus_cyc_o => req.cyc,
    xbus_dat_i => rom_rsp.data,
    xbus_ack_i => rom_rsp.ack or mmio_ack,
    xbus_err_i => rom_rsp.err
  );

  rom_req <= req when req.we = '0' else xbus_req_terminate_c;
  rom: entity work.xbus_memory
  generic map (MEM_SIZE => 262144, MEM_LATE => 3, MEM_FILE => IMAGE_HEX)
  port map (clk, rstn, rom_req, rom_rsp);

  monitor: process(clk)
    variable total, start, delta : counts_t := (0, 0, 0);
    variable measuring : boolean := false;
    variable pass : natural := 0;

    procedure done(status : string) is
    begin
      report "RESULT exit=" & status & " " & stats(total);
      assert status = "0" report "Cache simulation failed" severity failure;
      std.env.finish;
    end procedure;
  begin
    if rising_edge(clk) then
      total.cycles := total.cycles + 1;
      mmio_ack <= '0';
      if req.cyc = '1' and req.stb = '1' then
        if is_x(req.addr) or is_x(req.tag(2)) or is_x(req.we) then done("bad_request"); end if;
        if req.we = '0' then
          -- Count every ROM beat, excluding internal DMEM and marker writes.
          if unsigned(req.addr(31 downto 18)) /= 0 then done("read_" & to_hstring(req.addr)); end if;
          if req.tag(2) = '1' then
            total.ifetch := total.ifetch + 1;
          else
            total.dload := total.dload + 1;
          end if;
        else
          if req.sel /= "1111" or is_x(req.data) or req.tag(2) /= '0' then done("bad_mmio"); end if;
          mmio_ack <= '1';
          case req.addr is
            when x"f0000000" =>
              if req.data = x"00000000" and (measuring or pass /= 2) then done("bad_pass_count"); end if;
              done(integer'image(to_integer(signed(req.data))));
            when x"f0000004" =>
              if req.data = x"00000001" and not measuring and pass < 2 then
                start := total;
                measuring := true;
              elsif req.data = x"00000000" and measuring then
                pass := pass + 1;
                delta := (total.cycles - start.cycles, total.ifetch - start.ifetch, total.dload - start.dload);
                report "MEASURE " & stats(delta) & " pass=" & natural'image(pass);
                measuring := false;
              else
                done("bad_marker");
              end if;
            when x"f0000008" => report "DIAG 0x" & to_hstring(req.data);
            when others => done("write_" & to_hstring(req.addr));
          end case;
        end if;
      end if;
      if total.cycles = MAX_CYCLES then done("timeout"); end if;
    end if;
  end process;
end architecture;
