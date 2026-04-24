program gps_nmea_oled_simple;

{$mode objfpc}
{$H-}

uses
  pico,
  gpio,
  i2c,
  platform,
  ssd1306_simple,
  uart;

const
  OLED_ADDR_PRIMARY = $3C;
  OLED_ADDR_SECONDARY = $3D;
  LED_PIN = PICO_DEFAULT_LED_PIN;
  GPS_UART_BAUD = 9600;
  GPS_UART_TX_PIN = 8;
  GPS_UART_RX_PIN = 9;
  REDRAW_INTERVAL_US = 250000;

var
  oled_addr: Byte;
  oled_ok: Boolean;
  raw_dr: LongWord;
  sentence: ShortString;
  utc_text: ShortString;
  lat_text: ShortString;
  lon_text: ShortString;
  alt_text: ShortString;
  hdop_text: ShortString;
  sat_text: ShortString;
  fix_text: ShortString;
  gps_status: Char;
  display_dirty: Boolean;
  last_redraw_us: QWord;

procedure show_line(row: Byte; const s: ShortString);
begin
  ssd1306_write_line(row, s);
end;

function init_oled: Boolean;
begin
  oled_addr := OLED_ADDR_PRIMARY;

  if ssd1306_probe(i2c0_hw, OLED_ADDR_PRIMARY) then
  begin
    oled_addr := OLED_ADDR_PRIMARY;
    Exit(ssd1306_init(i2c0_hw, oled_addr));
  end;

  if ssd1306_probe(i2c0_hw, OLED_ADDR_SECONDARY) then
  begin
    oled_addr := OLED_ADDR_SECONDARY;
    Exit(ssd1306_init(i2c0_hw, oled_addr));
  end;

  Result := False;
end;

procedure fatal_blink;
begin
  while True do
  begin
    gpio_put(LED_PIN, True);
    sleep_ms(100);
    gpio_put(LED_PIN, False);
    sleep_ms(100);
  end;
end;

function uart_read_byte_nowait(uart_hw: PUART_HW; out raw_value: LongWord): Boolean;
begin
  if (uart_hw^.fr and UART_FR_RXFE) <> 0 then
    Exit(False);

  raw_value := uart_hw^.dr;
  Result := True;
end;

function field_at(const s: ShortString; field_index: Byte; out field: ShortString): Boolean;
var
  i: Integer;
  current_field: Byte;
  field_start: Integer;
begin
  field := '';
  current_field := 0;
  field_start := 1;

  for i := 1 to Length(s) + 1 do
  begin
    if (i > Length(s)) or (s[i] = ',') or (s[i] = '*') then
    begin
      if current_field = field_index then
      begin
        field := Copy(s, field_start, i - field_start);
        Exit(True);
      end;
      Inc(current_field);
      field_start := i + 1;
    end;
  end;

  Result := False;
end;

function starts_with(const s, prefix: ShortString): Boolean;
begin
  Result := Copy(s, 1, Length(prefix)) = prefix;
end;

function format_time(const raw_value: ShortString): ShortString;
begin
  if Length(raw_value) < 6 then
    Exit('--:--:--');

  Result := Copy(raw_value, 1, 2) + ':' +
            Copy(raw_value, 3, 2) + ':' +
            Copy(raw_value, 5, 2);
end;

function merge_coord(const value_text, dir_text: ShortString): ShortString;
begin
  if value_text = '' then
    Exit('---');

  Result := value_text;
  if dir_text <> '' then
    Result := Result + dir_text[1];
end;

procedure redraw_display;
begin
  show_line(0, 'GPS ' + gps_status + ' ' + fix_text + ' S' + sat_text);
  show_line(1, 'UTC ' + utc_text);
  show_line(2, 'LAT ' + lat_text);
  show_line(3, 'LON ' + lon_text);
  show_line(4, 'ALT ' + alt_text);
  show_line(5, 'HDP ' + hdop_text);
  show_line(6, 'UART1 9600');
  show_line(7, 'GP8/GP9');
end;

procedure parse_gga(const s: ShortString);
var
  field_value: ShortString;
  lat_dir: ShortString;
  lon_value: ShortString;
  lon_dir: ShortString;
begin
  if field_at(s, 1, field_value) then
    utc_text := format_time(field_value);

  if field_at(s, 2, field_value) and field_at(s, 3, lat_dir) then
    lat_text := merge_coord(field_value, lat_dir);

  if field_at(s, 4, lon_value) and field_at(s, 5, lon_dir) then
    lon_text := merge_coord(lon_value, lon_dir);

  if field_at(s, 6, field_value) then
  begin
    if field_value = '0' then
      fix_text := 'NOFIX'
    else
      fix_text := 'FIX' + field_value;
  end;

  if field_at(s, 7, field_value) then
  begin
    if field_value = '' then
      sat_text := '00'
    else
      sat_text := field_value;
  end;

  if field_at(s, 8, field_value) then
  begin
    if field_value = '' then
      hdop_text := '--.--'
    else
      hdop_text := field_value;
  end;

  if field_at(s, 9, field_value) then
  begin
    if field_value = '' then
      alt_text := '---'
    else
      alt_text := field_value + 'M';
  end;

  display_dirty := True;
end;

procedure parse_rmc(const s: ShortString);
var
  field_value: ShortString;
begin
  if field_at(s, 1, field_value) then
    utc_text := format_time(field_value);

  if field_at(s, 2, field_value) and (field_value <> '') then
    gps_status := field_value[1];

  display_dirty := True;
end;

procedure parse_sentence(const s: ShortString);
begin
  if starts_with(s, '$GPGGA,') or starts_with(s, '$GNGGA,') then
    parse_gga(s)
  else if starts_with(s, '$GPRMC,') or starts_with(s, '$GNRMC,') then
    parse_rmc(s);
end;

begin
  stdio_init_all;

  gpio_init(LED_PIN);
  gpio_set_dir(LED_PIN, gdOutput);
  gpio_put(LED_PIN, False);

  i2c_set_pin(i2c0_hw, PICO_DEFAULT_I2C_SDA_PIN, PICO_DEFAULT_I2C_SCL_PIN);
  i2c_init(i2c0_hw, 400000);
  sleep_ms(100);

  oled_ok := init_oled;
  if not oled_ok then
    fatal_blink;

  ssd1306_clear;

  gps_status := 'V';
  utc_text := '--:--:--';
  lat_text := '---';
  lon_text := '---';
  alt_text := '---';
  hdop_text := '--.--';
  sat_text := '00';
  fix_text := 'NOFIX';
  sentence := '';
  display_dirty := True;
  last_redraw_us := time_us_64;

  uart_set_pin(uart1_hw, GPS_UART_TX_PIN, GPS_UART_RX_PIN);
  gpio_pull_up(GPS_UART_RX_PIN);
  uart_init(uart1_hw, GPS_UART_BAUD);

  redraw_display;

  while True do
  begin
    while uart_read_byte_nowait(uart1_hw, raw_dr) do
    begin
      if (Byte((raw_dr shr 8) and $0F) = 0) then
      begin
        case Char(Byte(raw_dr and $FF)) of
          #10:
            begin
              if sentence <> '' then
                parse_sentence(sentence);
              sentence := '';
            end;
          #13:
            ;
        else
          begin
            if Length(sentence) < 82 then
              sentence := sentence + Char(Byte(raw_dr and $FF))
            else
              sentence := '';
          end;
        end;
      end;
    end;

    if display_dirty and ((time_us_64 - last_redraw_us) >= REDRAW_INTERVAL_US) then
    begin
      redraw_display;
      last_redraw_us := time_us_64;
      display_dirty := False;
      gpio_put(LED_PIN, not gpio_get(LED_PIN));
    end;
  end;
end.