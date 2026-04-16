unit ssd1306_simple;

{$mode objfpc}
{$H-}

interface

uses
  i2c;

function ssd1306_probe(i2c_hw: PI2C_HW; addr: Byte): Boolean;
function ssd1306_init(i2c_hw: PI2C_HW; addr: Byte): Boolean;
procedure ssd1306_clear;
procedure ssd1306_write_line(row: Byte; const s: ShortString);
procedure ssd1306_fill(pattern: Byte);

implementation

uses
  pico;

const
  OLED_WIDTH = 128;
  OLED_PAGES = 8;

var
  g_i2c: PI2C_HW;
  g_addr: Byte;

procedure send_cmd(cmd: Byte);
var
  buf: array[0..1] of Byte;
begin
  buf[0] := $00;
  buf[1] := cmd;
  i2c_write_blocking(g_i2c, g_addr, @buf[0], 2, False);
end;

function send_cmd_checked(cmd: Byte): Boolean;
var
  buf: array[0..1] of Byte;
begin
  buf[0] := $00;
  buf[1] := cmd;
  Result := i2c_write_blocking(g_i2c, g_addr, @buf[0], 2, False) = 2;
end;

procedure set_cursor(col, page: Byte);
begin
  send_cmd($B0 or (page and $07));
  send_cmd($00 or (col and $0F));
  send_cmd($10 or ((col shr 4) and $0F));
end;

procedure glyph_for(ch: Char; var g: array of Byte);
begin
  g[0] := 0;
  g[1] := 0;
  g[2] := 0;
  g[3] := 0;
  g[4] := 0;

  case ch of
    ' ': begin g[0] := $00; g[1] := $00; g[2] := $00; g[3] := $00; g[4] := $00; end;
    '.': begin g[0] := $00; g[1] := $60; g[2] := $60; g[3] := $00; g[4] := $00; end;
    ':': begin g[0] := $00; g[1] := $36; g[2] := $36; g[3] := $00; g[4] := $00; end;
    '+': begin g[0] := $08; g[1] := $08; g[2] := $3E; g[3] := $08; g[4] := $08; end;
    '-': begin g[0] := $08; g[1] := $08; g[2] := $08; g[3] := $08; g[4] := $08; end;

    '0': begin g[0] := $3E; g[1] := $51; g[2] := $49; g[3] := $45; g[4] := $3E; end;
    '1': begin g[0] := $00; g[1] := $42; g[2] := $7F; g[3] := $40; g[4] := $00; end;
    '2': begin g[0] := $42; g[1] := $61; g[2] := $51; g[3] := $49; g[4] := $46; end;
    '3': begin g[0] := $21; g[1] := $41; g[2] := $45; g[3] := $4B; g[4] := $31; end;
    '4': begin g[0] := $18; g[1] := $14; g[2] := $12; g[3] := $7F; g[4] := $10; end;
    '5': begin g[0] := $27; g[1] := $45; g[2] := $45; g[3] := $45; g[4] := $39; end;
    '6': begin g[0] := $3C; g[1] := $4A; g[2] := $49; g[3] := $49; g[4] := $30; end;
    '7': begin g[0] := $01; g[1] := $71; g[2] := $09; g[3] := $05; g[4] := $03; end;
    '8': begin g[0] := $36; g[1] := $49; g[2] := $49; g[3] := $49; g[4] := $36; end;
    '9': begin g[0] := $06; g[1] := $49; g[2] := $49; g[3] := $29; g[4] := $1E; end;

    'A': begin g[0] := $7E; g[1] := $11; g[2] := $11; g[3] := $11; g[4] := $7E; end;
    'B': begin g[0] := $7F; g[1] := $49; g[2] := $49; g[3] := $49; g[4] := $36; end;
    'C': begin g[0] := $3E; g[1] := $41; g[2] := $41; g[3] := $41; g[4] := $22; end;
    'D': begin g[0] := $7F; g[1] := $41; g[2] := $41; g[3] := $22; g[4] := $1C; end;
    'E': begin g[0] := $7F; g[1] := $49; g[2] := $49; g[3] := $49; g[4] := $41; end;
    'F': begin g[0] := $7F; g[1] := $09; g[2] := $09; g[3] := $09; g[4] := $01; end;
    'G': begin g[0] := $3E; g[1] := $41; g[2] := $49; g[3] := $49; g[4] := $7A; end;
    'H': begin g[0] := $7F; g[1] := $08; g[2] := $08; g[3] := $08; g[4] := $7F; end;
    'I': begin g[0] := $00; g[1] := $41; g[2] := $7F; g[3] := $41; g[4] := $00; end;
    'J': begin g[0] := $20; g[1] := $40; g[2] := $41; g[3] := $3F; g[4] := $01; end;
    'K': begin g[0] := $7F; g[1] := $08; g[2] := $14; g[3] := $22; g[4] := $41; end;
    'L': begin g[0] := $7F; g[1] := $40; g[2] := $40; g[3] := $40; g[4] := $40; end;
    'M': begin g[0] := $7F; g[1] := $02; g[2] := $0C; g[3] := $02; g[4] := $7F; end;
    'N': begin g[0] := $7F; g[1] := $04; g[2] := $08; g[3] := $10; g[4] := $7F; end;
    'O': begin g[0] := $3E; g[1] := $41; g[2] := $41; g[3] := $41; g[4] := $3E; end;
    'P': begin g[0] := $7F; g[1] := $09; g[2] := $09; g[3] := $09; g[4] := $06; end;
    'Q': begin g[0] := $3E; g[1] := $41; g[2] := $51; g[3] := $21; g[4] := $5E; end;
    'R': begin g[0] := $7F; g[1] := $09; g[2] := $19; g[3] := $29; g[4] := $46; end;
    'S': begin g[0] := $46; g[1] := $49; g[2] := $49; g[3] := $49; g[4] := $31; end;
    'T': begin g[0] := $01; g[1] := $01; g[2] := $7F; g[3] := $01; g[4] := $01; end;
    'U': begin g[0] := $3F; g[1] := $40; g[2] := $40; g[3] := $40; g[4] := $3F; end;
    'V': begin g[0] := $1F; g[1] := $20; g[2] := $40; g[3] := $20; g[4] := $1F; end;
    'W': begin g[0] := $7F; g[1] := $20; g[2] := $18; g[3] := $20; g[4] := $7F; end;
    'X': begin g[0] := $63; g[1] := $14; g[2] := $08; g[3] := $14; g[4] := $63; end;
    'Y': begin g[0] := $03; g[1] := $04; g[2] := $78; g[3] := $04; g[4] := $03; end;
    'Z': begin g[0] := $61; g[1] := $51; g[2] := $49; g[3] := $45; g[4] := $43; end;
  else
    begin g[0] := $02; g[1] := $01; g[2] := $59; g[3] := $09; g[4] := $06; end;
  end;
end;

procedure ssd1306_write_char(ch: Char);
var
  glyph: array[0..4] of Byte;
  outbuf: array[0..6] of Byte;
begin
  glyph_for(ch, glyph);

  outbuf[0] := $40;
  outbuf[1] := glyph[0];
  outbuf[2] := glyph[1];
  outbuf[3] := glyph[2];
  outbuf[4] := glyph[3];
  outbuf[5] := glyph[4];
  outbuf[6] := $00;

  i2c_write_blocking(g_i2c, g_addr, @outbuf[0], 7, False);
end;

function ssd1306_probe(i2c_hw: PI2C_HW; addr: Byte): Boolean;
var
  probe: Byte;
begin
  g_i2c := i2c_hw;
  g_addr := addr;
  probe := $00;
  Result := i2c_write_blocking(g_i2c, g_addr, @probe, 1, False) = 1;
end;

function ssd1306_init(i2c_hw: PI2C_HW; addr: Byte): Boolean;
begin
  g_i2c := i2c_hw;
  g_addr := addr;

  Result :=
    send_cmd_checked($AE) and
    send_cmd_checked($D5) and send_cmd_checked($80) and
    send_cmd_checked($A8) and send_cmd_checked($3F) and
    send_cmd_checked($D3) and send_cmd_checked($00) and
    send_cmd_checked($40) and
    send_cmd_checked($8D) and send_cmd_checked($14) and
    send_cmd_checked($20) and send_cmd_checked($00) and
    send_cmd_checked($A1) and
    send_cmd_checked($C8) and
    send_cmd_checked($DA) and send_cmd_checked($12) and
    send_cmd_checked($81) and send_cmd_checked($CF) and
    send_cmd_checked($D9) and send_cmd_checked($F1) and
    send_cmd_checked($DB) and send_cmd_checked($40) and
    send_cmd_checked($A4) and
    send_cmd_checked($A6) and
    send_cmd_checked($AF);

  sleep_ms(20);
end;

procedure ssd1306_fill(pattern: Byte);
var
  page: Byte;
  i: Word;
  outbuf: array[0..16] of Byte;
begin
  outbuf[0] := $40;
  for i := 1 to High(outbuf) do
    outbuf[i] := pattern;

  for page := 0 to OLED_PAGES - 1 do
  begin
    set_cursor(0, page);
    for i := 0 to (OLED_WIDTH div High(outbuf)) - 1 do
      i2c_write_blocking(g_i2c, g_addr, @outbuf[0], SizeOf(outbuf), False);
  end;
end;

procedure ssd1306_clear;
begin
  ssd1306_fill($00);
end;

procedure ssd1306_write_line(row: Byte; const s: ShortString);
var
  i: Integer;
  ch: Char;
  max_chars: Integer;
begin
  if row >= OLED_PAGES then
    Exit;

  set_cursor(0, row);
  max_chars := OLED_WIDTH div 6;

  for i := 1 to max_chars do
  begin
    if i <= Length(s) then
      ch := UpCase(s[i])
    else
      ch := ' ';

    ssd1306_write_char(ch);
  end;
end;

end.
