-- 0xffff0000 belongs to the internal debug module, not XBUS. Bind a
-- simulation-only architecture to that slot in the private simulation library.
library ieee;
use ieee.std_logic_1164.all;
use work.neorv32_package.all;

package lab_mmio is
  signal req : bus_req_t;
end package;

architecture benchmark of neorv32_debug_dm is
begin
  ndmrstn_o  <= '1';
  halt_req_o <= (others => '0');
  dmi_rsp_o  <= dmi_rsp_terminate_c;
  work.lab_mmio.req <= bus_req_i;
  bus_rsp_o <= (ack => bus_req_i.stb, err => '0', data => (others => '0')) when rising_edge(clk_i);
end architecture;

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.neorv32_package.all;
use work.lab_mmio.all;

entity cache_monitor is
  generic (MAX_CYCLES : positive);
  port (clk : in std_ulogic; mem : in xbus_req_t);
end entity;

architecture sim of cache_monitor is
  type counts_t is record
    cycles, ifetch, dload : natural;
  end record;

  function stats(c : counts_t) return string is
  begin
    return "cycles=" & natural'image(c.cycles) & " xbus_i=" & natural'image(c.ifetch) & " xbus_d=" & natural'image(c.dload);
  end function;
begin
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
      -- Count each external word request (including every beat of a fill),
      -- not CPU requests, cache misses, internal DMEM or marker writes.
      if mem.cyc = '1' and mem.stb = '1' then
        if mem.we /= '0' then done("rom_write"); end if;
        if mem.tag(2) = '1' then
          total.ifetch := total.ifetch + 1;
        else
          total.dload := total.dload + 1;
        end if;
      end if;
      if req.stb = '1' then
        if req.rw /= '1' or req.ben /= "1111" or is_x(req.data) then done("bad_mmio"); end if;
        case req.addr is
          when x"ffff0000" =>
            if measuring and req.data = x"00000000" then done("missing_stop"); end if;
            done(integer'image(to_integer(signed(req.data))));
          when x"ffff0004" =>
            if req.data = x"00000001" and not measuring then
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
          when x"ffff0008" => report "DIAG 0x" & to_hstring(req.data);
          when others => done("access_" & to_hstring(req.addr));
        end case;
      end if;
      if total.cycles = MAX_CYCLES then done("timeout"); end if;
    end if;
  end process;
end architecture;
