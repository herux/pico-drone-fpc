program oled_i2c_log;

{$mode objfpc}
{$H-}

uses
  pico,
  gpio,
  i2c,
  platform,
  ssd1306_simple;

const
  OLED_ADDR_PRIMARY = $3C;
  OLED_ADDR_SECONDARY = $3D;
  LED_PIN = PICO_DEFAULT_LED_PIN;

var
  tick: LongWord;
  oled_addr: Byte;
  oled_ok: Boolean;
  tick_str: ShortString;
  line: ShortString;

begin
  stdio_init_all;
  gpio_init(LED_PIN);
  gpio_set_dir(LED_PIN, gdOutput);

  i2c_set_pin(i2c0_hw, PICO_DEFAULT_I2C_SDA_PIN, PICO_DEFAULT_I2C_SCL_PIN);
  i2c_init(i2c0_hw, 400000);

  sleep_ms(100);

  oled_ok := False;
  oled_addr := OLED_ADDR_PRIMARY;

  if ssd1306_probe(i2c0_hw, OLED_ADDR_PRIMARY) then
  begin
    oled_addr := OLED_ADDR_PRIMARY;
    oled_ok := ssd1306_init(i2c0_hw, oled_addr);
  end
  else if ssd1306_probe(i2c0_hw, OLED_ADDR_SECONDARY) then
  begin
    oled_addr := OLED_ADDR_SECONDARY;
    oled_ok := ssd1306_init(i2c0_hw, oled_addr);
  end;

  if not oled_ok then
  begin
    while True do
    begin
      gpio_put(LED_PIN, True);
      sleep_ms(120);
      gpio_put(LED_PIN, False);
      sleep_ms(120);
    end;
  end;

  ssd1306_fill($FF);
  sleep_ms(250);
  ssd1306_clear;

  ssd1306_write_line(0, 'PICO DRONE LOG');
  ssd1306_write_line(1, 'I2C0 + OLED OK');
  if oled_addr = OLED_ADDR_PRIMARY then
    ssd1306_write_line(2, 'ADDR 0X3C')
  else
    ssd1306_write_line(2, 'ADDR 0X3D');

  tick := 0;
  while True do
  begin
    Inc(tick);

    Str(tick:6, tick_str);
    line := 'TICK ' + tick_str;

    ssd1306_write_line(4, 'STATUS: NOMINAL');
    ssd1306_write_line(5, line);

    sleep_ms(500);
  end;
end.
