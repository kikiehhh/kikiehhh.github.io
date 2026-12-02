#!/data/data/com.termux/files/usr/bin/bash
# Pasang Loki v1 di HP Android (Termux dari F-Droid). Pakai:
#   curl -fsSL https://kikiehhh.github.io/loki/termux.sh | bash
# Yang ditanya cuma LOKI_BOOT_KEY (tidak tampil saat diketik/ditempel). Tidak ada rahasia di file ini.
set -eo pipefail
umask 077
REPO=kikiehhh/loki-v1
AKSES_URL=https://kikiehhh.github.io/loki/termux-akses.enc
R="$HOME/loki-v1"; L="$HOME/.loki"
say(){ printf '\n\033[1;36m== %s\033[0m\n' "$*"; }
die(){ printf '\n\033[1;31mGAGAL: %s\033[0m\n' "$*"; exit 1; }
[ -n "$PREFIX" ] && [ -d /data/data/com.termux ] || die "jalankan di aplikasi Termux (F-Droid)."


MIRRORS="https://packages-cf.termux.dev/apt/termux-main https://packages.termux.dev/apt/termux-main https://grimler.se/termux/termux-main https://mirror.accum.se/mirror/termux.dev/apt/termux-main"
APT_OPTS="-y -o Dpkg::Options::=--force-confnew -o Acquire::Retries=3"
apt_run(){ DEBIAN_FRONTEND=noninteractive apt-get $APT_OPTS "$@" </dev/null; }
set_mirror(){ printf 'deb %s stable main\n' "$1" > "$PREFIX/etc/apt/sources.list"; rm -rf "$PREFIX/etc/apt/sources.list.d/"*.list 2>/dev/null || true; }
# update + upgrade semua paket (wajib: paket lama bikin ffmpeg/lib error). Gagal -> coba mirror lain satu per satu.
refresh_pkgs(){
  local ok=0 m
  if apt_run update && apt_run upgrade; then ok=1; fi
  if [ $ok = 0 ]; then
    for m in $MIRRORS; do
      say "mirror bermasalah, coba: $m"
      set_mirror "$m"
      if apt_run update && apt_run upgrade; then ok=1; break; fi
    done
  fi
  [ $ok = 1 ] || die "tidak bisa update paket Termux (internet/mirror). Coba nanti, atau ganti mirror: termux-change-repo."
}

main() {
  TTY=/dev/tty; [ -r $TTY ] || die "butuh terminal interaktif."
  say "Loki v1 - pemasang Termux (v3)"
  termux-wake-lock 2>/dev/null || true

  say "1/6 Perbarui semua paket Termux (pkg upgrade) - beberapa menit, jangan tutup Termux"
  refresh_pkgs
  say "2/6 Pasang python, git, cryptography"
  apt_run install python git python-cryptography util-linux coreutils curl procps \
    || { set_mirror "${MIRRORS%% *}"; apt_run update && apt_run install python git python-cryptography util-linux coreutils curl procps; } \
    || die "pasang paket inti gagal. Coba: termux-change-repo lalu jalankan perintah ini lagi."
  # opsional: tidak wajib untuk chat/kendali/Pararel. Gagal = dilewati, Loki tetap jalan.
  say "   (opsional) ffmpeg & pillow untuk voice note/gambar"
  apt_run install ffmpeg python-pillow || echo "   dilewati: ffmpeg/pillow tidak terpasang (fitur voice note/gambar nonaktif, fitur lain normal)."
  ffmpeg -version >/dev/null 2>&1 || echo "   catatan: ffmpeg belum bisa dipakai; tidak masalah."
say "3/6 Kunci akses"
mkdir -p "$L"
KEY=""
if [ -s "$L/boot.key" ]; then
  printf 'Kunci lama ditemukan. Tekan Enter untuk pakai, atau tempel kunci baru: ' >$TTY
  read -rs KEY <$TTY || true; echo >$TTY
fi
if [ -z "$KEY" ] && [ -s "$L/boot.key" ]; then KEY="$(cat "$L/boot.key")"; fi
while read -rs -t 0.3 _junk <$TTY 2>/dev/null; do :; done
while [ -z "$KEY" ]; do
  printf 'Tempel LOKI_BOOT_KEY (tidak akan tampil), lalu Enter: ' >$TTY
  read -rs KEY <$TTY || true; echo >$TTY
done
curl -fsSL "$AKSES_URL" -o "$L/akses.enc" || die "tidak bisa unduh file akses (cek internet)."
TOKFN='import json,sys
from cryptography.fernet import Fernet
k=sys.stdin.read().strip().encode()
print(json.loads(Fernet(k).decrypt(open(sys.argv[1],"rb").read()))["GITHUB_TOKEN"],end="")'
T=""; TRY=0
while :; do
  KEY="$(printf '%s' "$KEY" | tr -d ' \r\n\t')"
  [ -n "$KEY" ] && { T="$(printf '%s' "$KEY" | python -c "$TOKFN" "$L/akses.enc" 2>/dev/null)" || T=""; }
  [ -n "$T" ] && break
  TRY=$((TRY+1)); [ $TRY -ge 4 ] && break
  [ -n "$KEY" ] && printf '\033[1;31mKunci belum cocok (coba %s/3).\033[0m\n' "$TRY" >$TTY
  # buang sisa ketikan lama yang nyangkut, biar tempelan berikutnya masuk utuh
  while read -rs -t 0.3 _junk <$TTY 2>/dev/null; do :; done
  printf 'Tempel LOKI_BOOT_KEY lagi (tidak akan tampil), lalu Enter: ' >$TTY
  read -rs KEY <$TTY || true; echo >$TTY
done
[ -n "$T" ] || die "kunci salah (tidak bisa membuka file akses). Cek lagi LOKI_BOOT_KEY."
printf '%s' "$KEY" > "$L/boot.key"; chmod 600 "$L/boot.key"; rm -f "$L/akses.enc"
echo "Kunci OK (berakhiran ...${KEY: -4}), disimpan di ~/.loki/boot.key (hanya bisa dibaca Termux)."
B64="$(printf 'x-access-token:%s' "$T" | base64 | tr -d '\n')"; unset T
gitauth(){ GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.extraHeader GIT_CONFIG_VALUE_0="Authorization: Basic $B64" git "$@"; }

say "4/6 Ambil kode Loki"
if [ -d "$R/.git" ]; then
  (cd "$R" && gitauth fetch -q origin main && git reset -q --hard origin/main) || die "git fetch gagal"
else
  rm -rf "$R"; gitauth clone -q --depth 20 "https://github.com/$REPO.git" "$R" || die "git clone gagal"
fi
unset B64
cd "$R"; chmod +x termux/*.sh

say "5/6 Pasang modul Python (ringan, tanpa compile kalau bisa)"
export BUILD_EXTENSION=no AIOHTTP_NO_EXTENSIONS=1 MULTIDICT_NO_EXTENSIONS=1 YARL_NO_EXTENSIONS=1 \
       FROZENLIST_NO_EXTENSIONS=1 PROPCACHE_NO_EXTENSIONS=1 PIP_DISABLE_PIP_VERSION_CHECK=1
export ANDROID_API_LEVEL="$(getprop ro.build.version.sdk 2>/dev/null || echo 24)"
if ! pip install -q -r termux/requirements-termux.txt; then
  say "pydantic-core perlu dikompilasi: pasang Rust dulu (10-25 menit sekali saja, biarkan layar menyala)"
  apt_run install rust binutils || die "pasang rust gagal"
  pip install -r termux/requirements-termux.txt || die "pip install gagal (lihat pesan di atas)"
fi
python -c "import google.genai, fastapi, uvicorn, bs4, cryptography" || die "modul Python belum lengkap"

say "6/6 Autostart (Termux:Boot) + perintah"
mkdir -p "$HOME/.termux/boot"
cat > "$HOME/.termux/boot/start-loki.sh" <<'B'
#!/data/data/com.termux/files/usr/bin/sh
termux-wake-lock
nohup "$HOME/loki-v1/termux/run.sh" >/dev/null 2>&1 &
B
chmod 700 "$HOME/.termux/boot/start-loki.sh"
BIN="$PREFIX/bin"
printf '#!/data/data/com.termux/files/usr/bin/sh\nnohup "$HOME/loki-v1/termux/run.sh" >/dev/null 2>&1 &\necho "Loki dinyalakan. Log: loki-log"\n' > "$BIN/loki-start"
printf '#!/data/data/com.termux/files/usr/bin/sh\ntouch "$HOME/.loki/stop"; pkill -f "loki-v1/termux/run.sh"; pkill -f "python render_start.py"; termux-wake-unlock 2>/dev/null; echo "Loki dimatikan (tidak auto-restart sampai loki-start)."\n' > "$BIN/loki-stop"
printf '#!/data/data/com.termux/files/usr/bin/sh\ntail -n 40 -f "$HOME/.loki/loki.log"\n' > "$BIN/loki-log"
printf '#!/data/data/com.termux/files/usr/bin/sh\nif pgrep -f "python render_start.py" >/dev/null; then echo "Loki: JALAN"; else echo "Loki: MATI"; fi\ngrep -E "lease|standby|mulai bot|polling|boot.enc" "$HOME/.loki/loki.log" 2>/dev/null | tail -n 5\n' > "$BIN/loki-status"
printf '#!/data/data/com.termux/files/usr/bin/sh\ncurl -fsSL https://kikiehhh.github.io/loki/termux.sh | bash\n' > "$BIN/loki-update"
chmod 755 "$BIN"/loki-start "$BIN"/loki-stop "$BIN"/loki-log "$BIN"/loki-status "$BIN"/loki-update

say "Selesai"
cat <<'M'
PENTING - hanya SATU Loki boleh polling Telegram:
  * Loki di box Grok TIDAK ikut kunci otomatis: pastikan sudah mati dulu.
  * Back4app / host lain yang pakai Loki v1 terbaru: otomatis gantian (HP standby sampai host lain berhenti).
Perintah: loki-start | loki-stop | loki-status | loki-log | loki-update
Wajib sekali: pasang aplikasi Termux:Boot (F-Droid) lalu buka sekali; matikan optimasi baterai untuk Termux & Termux:Boot.
M
printf 'Nyalakan Loki sekarang? [y/N] ' >$TTY
read -r ANS <$TTY || ANS=""
case "$ANS" in y|Y|ya|Ya) loki-start; sleep 20; loki-status ;; *) echo "Oke. Nyalakan nanti dengan: loki-start" ;; esac
}
main "$@"
