#!/bin/bash
# Wing Commander 2 SO1 - DarkOS (RG353V)
# Orijinal DOS SO1.EXE ile calisir. Native port seri secimini dinlemedigi icin DOS yolu.

XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}
if [ -d "/opt/system/Tools/PortMaster/" ]; then
  controlfolder="/opt/system/Tools/PortMaster"
elif [ -d "/opt/tools/PortMaster/" ]; then
  controlfolder="/opt/tools/PortMaster"
elif [ -d "$XDG_DATA_HOME/PortMaster/" ]; then
  controlfolder="$XDG_DATA_HOME/PortMaster"
else
  controlfolder="/roms/ports/PortMaster"
fi

source $controlfolder/control.txt
[ -f "${controlfolder}/mod_${CFW_NAME}.txt" ] && source "${controlfolder}/mod_${CFW_NAME}.txt"
get_controls

GAMEDIR="/$directory/ports/wc2so1dos"
cd "$GAMEDIR" || exit 1

# Log dosyasini EN BASTA olustur
LOGFILE="$GAMEDIR/log.txt"
echo "=== Wing Commander 2 SO1 v1 - $(date) ===" > "$LOGFILE"
echo "GAMEDIR: $GAMEDIR" >> "$LOGFILE"
echo "CFW: $CFW_NAME" >> "$LOGFILE"
echo "directory: $directory" >> "$LOGFILE"

# Izinler
$ESUDO chmod 666 /dev/tty0 2>/dev/null
$ESUDO chmod 666 /dev/uinput 2>/dev/null
timidity -c /etc/timidity/freepats.cfg -iA -j

# Emulator pakete dahil: wc2so1dos/dosbox/dosbox + wc2so1dos/lib/* (kurulum gerekmez).
# Paketteki yoksa sistemdekine duser.
EMU_BIN=""
if [ -x "$GAMEDIR/dosbox/dosbox" ]; then
  EMU_BIN="$GAMEDIR/dosbox/dosbox"
  export LD_LIBRARY_PATH="$GAMEDIR/lib:$LD_LIBRARY_PATH"
elif command -v dosbox >/dev/null 2>&1; then
  EMU_BIN="$(command -v dosbox)"
elif [ -x /usr/bin/dosbox ]; then
  EMU_BIN="/usr/bin/dosbox"
elif [ -x /usr/games/dosbox ]; then
  EMU_BIN="/usr/games/dosbox"
elif [ -x /usr/local/bin/dosbox ]; then
  EMU_BIN="/usr/local/bin/dosbox"
fi

if [ -z "$EMU_BIN" ]; then
  echo "HATA: Emulator bulunamadı!" | tee -a "$LOGFILE"
  echo "Lütfen su komutu calistir: sudo apt update && sudo apt install -y dosbox" | tee -a "$LOGFILE"
  sleep 4
  exit 1
fi

echo "Emulator bulundu: $EMU_BIN" >> "$LOGFILE"

# ayar dosyasi var mi kontrol et
if [ ! -f "$GAMEDIR/dosbox.conf" ]; then
  echo "HATA: dosbox.conf bulunamadi!" | tee -a "$LOGFILE"
  sleep 3
  exit 1
fi

# gptokeyb baslat

# Volky Klavye ismi+callsign+istatistik: isim.txt ve callsign.txt varsa pilot ismini ve puanlari kayit dosyasina yaz.
ISIM_FILE="/$directory/ports/vkklavye/isim.txt"
CALLSIGN_FILE="/$directory/ports/vkklavye/callsign.txt"
python3 - "$ISIM_FILE" "$CALLSIGN_FILE" "$GAMEDIR/GAMEDAT/SAVEGAME.SO1" >> "$LOGFILE" 2>&1 << 'PYEOF'
import os, sys, struct
isim_f, cs_f, save_p = sys.argv[1], sys.argv[2], sys.argv[3]
def oku(yol):
    try:
        t = open(yol).read().strip()
    except Exception:
        return ''
    if not t or len(t) > 12 or not all(32 <= ord(c) < 127 for c in t):
        return ''
    return t
isim = oku(isim_f)
if not isim:
    print('Isim yok/gecersiz, atlaniyor'); sys.exit(0)
callsign = oku(cs_f) or isim
SIZE = 15048
SIG = b'Wing Commander II (c) 1991 Origin'
if os.path.isfile(save_p):
    d = bytearray(open(save_p,'rb').read())
    if len(d) != SIZE:
        d = bytearray(SIZE); fresh = True
    else:
        fresh = (d[0] != 1)
else:
    d = bytearray(SIZE); fresh = True
def put(o, t, n):
    b = t.encode('ascii')[:n-1]
    d[o:o+n] = b + b'\x00'*(n-len(b))
def put16(o, v):
    d[o:o+2] = struct.pack('<h', v)
for base in (0, 13376):
    d[base+0:base+2] = (1).to_bytes(2,'little')
    put(base+2, isim, 25); put(base+27, isim, 25); put(base+52, callsign, 13)
    d[base+98:base+134] = SIG + bytes([0])*(36-len(SIG))
    if fresh:
        d[base+65:base+67] = (2).to_bytes(2,'little')
        d[base+88:base+90] = (1).to_bytes(2,'little')
        d[base+90:base+92] = (0).to_bytes(2,'little')
    # pilot istatistikleri (jump pilot) - madalya yazilmiyor (field_45 yuklemeyi bozuyor)
    r = struct.unpack('<h', d[base+65:base+67])[0]
    put16(base+65, max(r, 4))  # rutbe: LT. COL. (mevcut daha yuksekse korunur)
    put16(base+67, 99)   # gorev sayisi (missions)
    put16(base+69, 999)  # dusman oldurme (kills)
open(save_p,'wb').write(bytes(d))
print('Isim+istatistik yazildi:', isim, '/', callsign, '->', save_p)
PYEOF
$GPTOKEYB "dosbox" -c "$GAMEDIR/wc2dos.gptk" &
echo "gptokeyb baslatildi" >> "$LOGFILE"

# Oyunu calistir
echo "Emulator baslatiliyor..." >> "$LOGFILE"
$EMU_BIN -conf "$GAMEDIR/dosbox.conf" -exit 2>&1 | tee -a "$LOGFILE"

# Temizlik
$ESUDO kill -9 $(pidof gptokeyb) 2>/dev/null
$ESUDO systemctl restart oga_events & >/dev/null 2>&1
printf "\033c" >> /dev/tty0

echo "=== Bitti - $(date) ===" >> "$LOGFILE"
