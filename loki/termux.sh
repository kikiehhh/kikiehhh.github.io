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


APT_OPTS=(-y -o Dpkg::Options::=--force-confold -o Acquire::Retries=3)
apt_run(){ DEBIAN_FRONTEND=noninteractive apt-get "${APT_OPTS[@]}" "$@" </dev/null; }

# Existing installs can update code even when optional phone media packages are broken.
update_existing(){
  local token header branch
  command -v git >/dev/null && command -v python >/dev/null && command -v base64 >/dev/null \
    || die "alat untuk update kode belum siap. Perbaiki paket Termux dulu."
  branch="$(git -C "$R" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
  [ "$branch" = main ] || die "checkout Loki bukan branch main; tidak diubah."
  # Installers and Android mounts can differ only in executable mode. Ignore unstaged mode bits,
  # but still stop for changed contents or any explicit staged change.
  git -C "$R" -c core.fileMode=false diff --quiet &&
    git -C "$R" -c core.fileMode=false diff --cached --quiet \
    || die "ada perubahan isi/staged di kode Loki; tidak ditimpa. Cek dengan git -C ~/loki-v1 -c core.fileMode=false status --short --untracked-files=no."
  [ -r "$R/termux/tok.py" ] && [ -r "$R/boot.enc" ] \
    || die "file akses instalasi Loki tidak lengkap; data tidak diubah."
  token="$(python "$R/termux/tok.py" "$R/boot.enc" < "$L/boot.key" 2>/dev/null)" \
    || die "akses GitHub dari instalasi lama belum bisa dibuka."
  [ -n "$token" ] || die "akses GitHub dari instalasi lama kosong."
  header="$(printf 'x-access-token:%s' "$token" | base64 | tr -d '\n')"; unset token
  GIT_TERMINAL_PROMPT=0 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://github.com/.extraHeader \
    GIT_CONFIG_VALUE_0="Authorization: Basic $header" \
    git -C "$R" -c core.fileMode=false pull --ff-only "https://github.com/$REPO.git" main \
    || die "update Git gagal; kode/data lokal tidak ditimpa paksa."
  unset header
  say "Kode Loki diperbarui. Paket Termux dan data Loki tidak diubah."
  echo "Untuk memakai versi baru, kirim /restart ke bot yang sedang jalan."
}

refresh_pkgs(){
  apt_run update || die "gagal memuat daftar paket Termux. Cek internet/mirror dengan termux-change-repo."
  apt_run --no-remove dist-upgrade \
    || die "upgrade/konfigurasi paket Termux gagal (lihat error di atas). Bukan otomatis masalah mirror."
}

main() {
  if [ -d "$R/.git" ] && [ -s "$L/boot.key" ]; then
    update_existing
    return
  fi
  [ "${1:-}" != --update-only ] || die "instalasi yang ada tidak lengkap; tidak menjalankan pemasangan ulang."
  TTY=/dev/tty; [ -r $TTY ] || die "butuh terminal interaktif."
  say "Loki v1 - pemasang Termux (v3)"
  termux-wake-lock 2>/dev/null || true

  say "1/6 Perbarui semua paket Termux (pkg upgrade) - beberapa menit, jangan tutup Termux"
  refresh_pkgs
  say "2/6 Pasang python, git, cryptography"
  apt_run install python git python-cryptography util-linux coreutils curl procps cronie \
    || die "pasang paket inti gagal (lihat baris apt/dpkg di atas)."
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
echo "Kunci akses tersimpan lokal (mode 600)."
B64="$(printf 'x-access-token:%s' "$T" | base64 | tr -d '\n')"; unset T
gitauth(){ GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.extraHeader GIT_CONFIG_VALUE_0="Authorization: Basic $B64" git "$@"; }

say "4/6 Ambil kode Loki"
if [ -d "$R/.git" ]; then
  (cd "$R" && gitauth pull -q --ff-only "https://github.com/$REPO.git" main) || die "git fetch gagal"
else
  [ ! -e "$R" ] || die "folder Loki sudah ada dan bukan checkout Git; tidak dihapus."
  gitauth clone -q --depth 20 "https://github.com/$REPO.git" "$R" || die "git clone gagal"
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
bash "$R/termux/ensure.sh"   # skrip boot + perintah loki-* + watchdog (crond) dipasang di sana

say "Selesai"
cat <<'M'
PENTING - hanya SATU Loki boleh polling Telegram:
  * Loki di box Grok TIDAK ikut kunci otomatis: pastikan sudah mati dulu.
  * Back4app / host lain yang pakai Loki v1 terbaru: otomatis gantian (HP standby sampai host lain berhenti).
Perintah: loki-start | loki-stop | loki-status | loki-log | loki-update | loki-fix
Wajib sekali: pasang aplikasi Termux:Boot (F-Droid) lalu buka sekali; matikan optimasi baterai untuk Termux & Termux:Boot.
M
printf 'Nyalakan Loki sekarang? [y/N] ' >$TTY
read -r ANS <$TTY || ANS=""
case "$ANS" in y|Y|ya|Ya) loki-start; sleep 20; loki-status ;; *) echo "Oke. Nyalakan nanti dengan: loki-start" ;; esac
}
main "$@"
