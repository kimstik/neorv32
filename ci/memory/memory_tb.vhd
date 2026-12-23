-- CPU-only, independent synchronous instruction and data ports, no caches.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.textio.all;
use work.neorv32_package.all;

entity memory_tb is
  generic (
    IMAGE_HEX  : string := "image.hex";
    HW_ZCMP    : boolean := false;
    MEASURE    : boolean := true;
    IWS        : natural range 0 to 3 := 0;
    DWS        : natural range 0 to 3 := 0;
    MAX_CYCLES : positive := 1000000
  );
end entity;

architecture sim of memory_tb is
  signal clk, rstn : std_ulogic := '0';
  signal ireq, dreq : bus_req_t;
  signal irsp, drsp : bus_rsp_t := rsp_terminate_c;

  type memory_t is array (natural range <>) of std_ulogic_vector(31 downto 0);
  type counts_t is record
    cycles, fetch, data : natural;
  end record;

  function stats(c : counts_t) return string is
  begin
    return "cycles=" & natural'image(c.cycles) & " fetch=" & natural'image(c.fetch) & " data=" & natural'image(c.data);
  end function;
begin
  clk <= not clk after 5 ns;
  rstn <= '1' after 22 ns;

  cpu: entity work.neorv32_cpu
  generic map (
    RISCV_ISA_M      => true,
    RISCV_ISA_C      => true,
`if HAS_ZCMP = "1" then
    RISCV_ISA_Zcmp   => HW_ZCMP,
`end if
    RISCV_ISA_Zicntr => true,
    RISCV_ISA_Zihpm  => true,
    HPM_NUM_CNTS     => 8,
    HPM_CNT_WIDTH    => 64
  )
  port map (
    clk_i      => clk,
    rstn_i     => rstn,
    mtime_i    => (others => '0'),
    msi_i      => '0',
    mei_i      => '0',
    mti_i      => '0',
    firq_i     => (others => '0'),
    dbi_i      => '0',
`if HAS_FENCED = "1" then
    fenced_i   => '1',
`end if
`if HAS_MISS = "1" then
    ic_miss_i  => '0',
    dc_miss_i  => '0',
`end if
    ibus_req_o => ireq,
    ibus_rsp_i => irsp,
    dbus_req_o => dreq,
    dbus_rsp_i => drsp
  );

  memory: process
    file image : text;
    variable row : line;
    variable good, measuring, measured : boolean := false;
    variable rom : memory_t(0 to 65535) := (others => (others => '0'));
    variable ram : memory_t(0 to 16383) := (others => (others => '0'));
    variable idx : natural := 0;
    variable rdata : std_ulogic_vector(31 downto 0);
    variable total, start, delta : counts_t := (0, 0, 0);
    variable i, d : bus_req_t := req_terminate_c;
    variable iw, dw : natural := 0;

    procedure done(status : string) is
    begin
      report "RESULT exit=" & status & " " & stats(total);
      assert status = "0" report "CPU simulation failed" severity failure;
      std.env.finish;
    end procedure;

    -- Capture the entire single-shot request. WS=0 drives ACK immediately
    -- after this edge, like synchronous RAM; each wait adds one full clock.
    procedure advance(req : bus_req_t; ws : natural; variable held : inout bus_req_t; variable left : inout natural) is
    begin
      if held.stb = '1' then
        if req.stb /= '0' then done("overlap"); end if;
        if req.addr /= held.addr or req.ben /= held.ben or req.rw /= held.rw or req.meta /= held.meta or
           req.lock /= held.lock or req.amo /= held.amo or req.burst /= held.burst or
           (held.rw = '1' and req.data /= held.data) then done("unstable_request"); end if;
      end if;
      if req.stb = '1' then
        if is_x(req.addr) then done("unknown_address"); end if;
        if is_x(req.rw) or req.lock /= '0' or req.amo /= '0' or req.burst /= '0' then done("bad_request"); end if;
        case req.addr(1 downto 0) is
          when "00" => if req.ben /= "0001" and req.ben /= "0011" and req.ben /= "1111" then done("bad_lanes"); end if;
          when "01" => if req.ben /= "0010" then done("bad_lanes"); end if;
          when "10" => if req.ben /= "0100" and req.ben /= "1100" then done("bad_lanes"); end if;
          when others => if req.ben /= "1000" then done("bad_lanes"); end if;
        end case;
        held := req;
        left := ws;
      elsif left /= 0 then
        left := left - 1;
      else
        held.stb := '0';
      end if;
    end procedure;
  begin
    file_open(image, IMAGE_HEX, read_mode);
    while not endfile(image) loop
      readline(image, row);
      if idx = rom'length or row'length /= 8 then done("bad_image"); end if;
      hread(row, rom(idx), good);
      if not good or is_x(rom(idx)) then done("bad_image"); end if;
      idx := idx + 1;
    end loop;
    if idx = 0 then done("empty_image"); end if;
    file_close(image);

    loop
      wait until rising_edge(clk) and rstn = '1';
      total.cycles := total.cycles + 1;
      irsp <= rsp_terminate_c;
      drsp <= rsp_terminate_c;
      advance(ireq, IWS, i, iw);
      advance(dreq, DWS, d, dw);

      if i.stb = '1' and iw = 0 then
        if i.meta(0) /= '1' or i.rw /= '0' or i.ben /= "1111" then done("bad_fetch"); end if;
        total.fetch := total.fetch + 1;
        if unsigned(i.addr(31 downto 18)) /= 0 then done("fetch_" & to_hstring(i.addr)); end if;
        irsp.ack <= '1';
        irsp.data <= rom(to_integer(unsigned(i.addr(17 downto 2))));
      end if;

      if d.stb = '1' and dw = 0 then
        if d.meta(0) /= '0' then done("bad_data_access"); end if;
        total.data := total.data + 1;
        drsp.ack <= '1';
        if d.addr(31 downto 16) = x"8000" then
          idx := to_integer(unsigned(d.addr(15 downto 2)));
          if d.rw = '0' then
            rdata := ram(idx);
          else
            for b in 0 to 3 loop
              if d.ben(b) = '1' then
                ram(idx)(8*b+7 downto 8*b) := d.data(8*b+7 downto 8*b);
              end if;
            end loop;
          end if;
        elsif unsigned(d.addr(31 downto 18)) = 0 and d.rw = '0' then
          rdata := rom(to_integer(unsigned(d.addr(17 downto 2))));
        elsif d.rw = '1' and d.ben = "1111" and not is_x(d.data) then
          case d.addr is
            when x"f0000000" =>
              if d.data = x"00000000" and (measuring or measured /= MEASURE) then done("bad_measurement_count"); end if;
              done(integer'image(to_integer(signed(d.data))));
            when x"f0000004" =>
              -- Count completions after start through stop, excluding both marker stores.
              if d.data = x"00000001" and MEASURE and not measuring and not measured then
                start := total;
                measuring := true;
              elsif d.data = x"00000000" and measuring then
                delta := (total.cycles - start.cycles, total.fetch - start.fetch, total.data - start.data - 1);
                if delta.data = 0 then done("empty_measurement"); end if;
                report "MEASURE " & stats(delta);
                measuring := false;
                measured := true;
              else
                done("bad_marker");
              end if;
            when x"f0000008" => report "DIAG 0x" & to_hstring(d.data);
            when others => done("write_" & to_hstring(d.addr));
          end case;
        else
          done("access_" & to_hstring(d.addr));
        end if;
        if d.rw = '0' then
          for b in 0 to 3 loop
            if d.ben(b) = '0' then rdata(8*b+7 downto 8*b) := (others => 'X'); end if;
          end loop;
          drsp.data <= rdata;
        end if;
      end if;
      if total.cycles = MAX_CYCLES then done("timeout"); end if;
    end loop;
  end process;
end architecture;
