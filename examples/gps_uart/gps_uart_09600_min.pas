program gps_uart_09600_min;

{$mode objfpc}
{$H-}

uses
  pico,
  gpio,
  i2c,
  platform,
  rp2040,
  ssd1306_simple,
  uart;

const
  OLED_ADDR_PRIMARY = $3C;
  OLED_ADDR_SECONDARY = $3D;
  LED_PIN = PICO_DEFAULT_LED_PIN;
  GPS_UART_BAUD = 9600;
  GPS_UART_TX_PIN = 8;
  GPS_UART_RX_PIN = 9;
  SAMPLE_LOOPS = 800;

var
  oled_addr: Byte;
  oled_ok: Boolean;
  byte_count: LongWord;
  last_byte: Byte;
  sample_loop_count: LongWord;
  actual_baud: LongWord;
  fail_line: ShortString;
  last_rsr: Byte;
  last_dr_err: Byte;
  current_level: Boolean;
  raw_dr: LongWord;

procedure append_reset_state(var s: ShortString; reset_bits: LongWord);
begin
  s := s + ' R';
  if (resets_hw^.reset and reset_bits) <> 0 then
    s := s + '1'
  else
    s := s + '0';

  s := s + 'D';
  if (resets_hw^.reset_done and reset_bits) <> 0 then
    s := s + '1'
  else
    s := s + '0';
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

function hex_digit(value: Byte): Char;
begin
  if value < 10 then
    Result := Chr(Ord('0') + value)
  else
    Result := Chr(Ord('A') + value - 10);
end;

procedure append_hex_byte(var s: ShortString; value: Byte);
begin
  s := s + hex_digit((value shr 4) and $0F);
  s := s + hex_digit(value and $0F);
end;

procedure show_line0(const s: ShortString);
begin
  ssd1306_write_line(0, s);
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

procedure show_status;
var
  line: ShortString;
  count_value: LongWord;
begin
  line := 'L96 B0000 00 R0';

  if current_level then
    line[1] := 'H';

  count_value := byte_count;
  if count_value > 9999 then
    count_value := 9999;

  line[6] := Chr(Ord('0') + ((count_value div 1000) mod 10));
  line[7] := Chr(Ord('0') + ((count_value div 100) mod 10));
  line[8] := Chr(Ord('0') + ((count_value div 10) mod 10));
  line[9] := Chr(Ord('0') + (count_value mod 10));
  line[11] := hex_digit((last_byte shr 4) and $0F);
  line[12] := hex_digit(last_byte and $0F);
  line[15] := hex_digit(last_rsr and $0F);

  show_line0(line);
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
  show_line0('UART 09600');
  sleep_ms(800);

  show_line0('UART PIN');
  uart_set_pin(uart1_hw, GPS_UART_TX_PIN, GPS_UART_RX_PIN);
  sleep_ms(300);

  gpio_pull_up(GPS_UART_RX_PIN);

  show_line0('UART INIT');
  actual_baud := uart_init(uart1_hw, GPS_UART_BAUD);

  fail_line := 'U';
  append_reset_state(fail_line, RESETS_RESET_UART1_BITS);
  fail_line := fail_line + ' F';
  append_hex_byte(fail_line, Byte(uart1_hw^.fr and $FF));
  show_line0(fail_line);
  sleep_ms(1000);

  byte_count := 0;
  last_byte := 0;
  last_rsr := 0;
  last_dr_err := 0;

  while True do
  begin
    last_rsr := 0;
    last_dr_err := 0;
    sample_loop_count := 0;
    while sample_loop_count < SAMPLE_LOOPS do
    begin
      current_level := gpio_get(GPS_UART_RX_PIN);

      if (uart1_hw^.rsr and $0F) <> 0 then
      begin
        last_rsr := Byte(uart1_hw^.rsr and $0F);
        uart1_hw^.rsr := 0;
      end;

      if uart_read_byte_nowait(uart1_hw, raw_dr) then
      begin
        last_byte := Byte(raw_dr and $FF);
        Inc(byte_count);
        last_dr_err := Byte((raw_dr shr 8) and $0F);
        gpio_put(LED_PIN, not gpio_get(LED_PIN));
      end;

      Inc(sample_loop_count);
    end;

    show_status;
    sleep_ms(250);
  end;
end.