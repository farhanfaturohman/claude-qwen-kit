#!/usr/bin/env bash
# Pasang kit Claude + Qwen ke akun pengguna saat ini (Mac/Linux). Aman diulang (idempoten).
#   ./install.sh            pasang/perbarui
#   ./install.sh --uji      pasang lalu jalankan uji pembungkus (qwen palsu, tanpa biaya LLM)
#   QWEN_BASE_URL=https://.../v1 QWEN_API_KEY=... [QWEN_MODEL=flash-next-fp8] ./install.sh
#                           sekalian tulis kredensial Qwen ke ~/.qwen/settings.json (mode 600)
#   AGY=0 ./install.sh      tanpa memasang/login Antigravity (agy); pemeriksa memakai Qwen
set -euo pipefail
KIT="$(cd "$(dirname "$0")" && pwd)"
STAMP=$(date +%Y%m%d-%H%M%S)
CAD="$HOME/.claude/.cadangan-kit/$STAMP"
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
info() { printf '  • %s\n' "$*"; }
awas() { printf '  \033[33m⚠\033[0m %s\n' "$*"; }

echo "== Prasyarat"
kurang=0
for c in zsh python3 git; do
  if command -v "$c" >/dev/null; then ok "$c"; else awas "$c TIDAK ADA (wajib)"; kurang=1; fi
done
[[ $kurang == 1 ]] && { echo "Pasang dulu, mis. Debian/Ubuntu: sudo apt install -y zsh python3 git"; exit 1; }
for c in node qwen claude; do
  if command -v "$c" >/dev/null; then ok "$c"; else awas "$c belum ada — lihat README §Server"; fi
done
command -v uuidgen >/dev/null || info "uuidgen tak ada — pembungkus memakai cadangan python3 (tidak masalah)"
[[ "$(id -u)" == 0 ]] && awas "Berjalan sebagai root: Qwen --yolo bisa menjalankan perintah apa pun. Sebaiknya pakai pengguna biasa."

# salin atomik: tulis ke file sementara lalu mv (proses yang sedang jalan tetap memegang file lama)
pasang() {  # $1 sumber  $2 tujuan  $3 mode
  local src=$1 dst=$2
  mkdir -p "$(dirname "$dst")"
  if [[ -f "$dst" ]] && cmp -s "$src" "$dst"; then info "sama: ${dst/#$HOME/~}"; return; fi
  if [[ -f "$dst" ]]; then mkdir -p "$CAD"; cp -p "$dst" "$CAD/$(basename "$dst")"; fi
  cp "$src" "$dst.kit-tmp"; chmod "${3:-644}" "$dst.kit-tmp"; mv -f "$dst.kit-tmp" "$dst"
  ok "pasang: ${dst/#$HOME/~}"
}

echo "== Pembungkus (~/.claude/bin)"
for f in "$KIT"/bin/*; do pasang "$f" "$HOME/.claude/bin/$(basename "$f")" 755; done
zsh -n "$HOME/.claude/bin/qwen-exec" && ok "qwen-exec lolos cek sintaks"
mkdir -p "$HOME/.claude/qwen-logs"

echo "== Aturan global Claude (~/.claude/CLAUDE.md)"
pasang "$KIT/claude/CLAUDE.md" "$HOME/.claude/CLAUDE.md"

echo "== Status line progres Qwen (~/.claude/settings.json)"
python3 - "$HOME/.claude/settings.json" <<'PY'
import json, os, sys
p = sys.argv[1]
d = json.load(open(p)) if os.path.exists(p) and os.path.getsize(p) else {}
mau = {"type": "command", "command": "~/.claude/bin/qwen-status", "padding": 0, "refreshInterval": 5}
lama = d.get("statusLine")
if lama == mau:
    print("  • sama: statusLine")
else:
    if lama and "qwen-status" not in json.dumps(lama):
        print("  ⚠ statusLine lama diganti (cadangan: settings.json.bak-kit):", json.dumps(lama)[:120])
        if os.path.exists(p):
            open(p + ".bak-kit", "w").write(open(p).read())
    d["statusLine"] = mau
    os.makedirs(os.path.dirname(p), exist_ok=True)
    json.dump(d, open(p, "w"), indent=2, ensure_ascii=False)
    print("  ✓ statusLine qwen-status dipasang (refresh 5 dtk)")
PY

echo "== Qwen (~/.qwen)"
pasang "$KIT/qwen/QWEN.md" "$HOME/.qwen/QWEN.md"
if [[ -n "${QWEN_API_KEY:-}" ]]; then
  # Kredensial dari lingkungan (prompt/pemasang): tulis ke ~/.qwen/settings.json (600), tak pernah ke repo.
  [[ -z "${QWEN_BASE_URL:-}" ]] && { awas "QWEN_API_KEY diberikan tanpa QWEN_BASE_URL"; exit 1; }
  mkdir -p "$HOME/.qwen"
  [[ -f "$HOME/.qwen/settings.json" ]] && { mkdir -p "$CAD"; cp -p "$HOME/.qwen/settings.json" "$CAD/qwen-settings.json"; chmod 600 "$CAD/qwen-settings.json"; }
  umask 077
  python3 - "$KIT/qwen/settings.contoh.json" "$HOME/.qwen/settings.json" <<'PY'
import json, os, sys
contoh = json.load(open(sys.argv[1])); p = sys.argv[2]
d = json.load(open(p)) if os.path.exists(p) and os.path.getsize(p) else {}
url, kunci = os.environ["QWEN_BASE_URL"].rstrip("/"), os.environ["QWEN_API_KEY"]
model = os.environ.get("QWEN_MODEL") or contoh["model"]["name"]
prov = json.loads(json.dumps(contoh["modelProviders"]["openai"][0])); prov["id"] = model; prov["baseUrl"] = url
envkey = prov["envKey"]
daftar = [m for m in d.setdefault("modelProviders", {}).setdefault("openai", []) if m.get("id") != model]
d["modelProviders"]["openai"] = [prov] + daftar
d.setdefault("security", {}).setdefault("auth", {})["selectedType"] = "openai"
d["model"] = {"name": model, "baseUrl": url}
d.setdefault("$version", contoh.get("$version", 4))
d.setdefault("memory", contoh["memory"])
d.setdefault("env", {})[envkey] = kunci
json.dump(d, open(p, "w"), indent=2, ensure_ascii=False)
print(f"  ✓ kredensial Qwen ditulis: model={model} url={url} kunci=***{kunci[-4:]}")
PY
  chmod 600 "$HOME/.qwen/settings.json"
elif [[ -f "$HOME/.qwen/settings.json" ]]; then
  info "~/.qwen/settings.json sudah ada — tidak disentuh"
else
  mkdir -p "$HOME/.qwen"
  cp "$KIT/qwen/settings.contoh.json" "$HOME/.qwen/settings.json"; chmod 600 "$HOME/.qwen/settings.json"
  awas "~/.qwen/settings.json dibuat dari contoh — isi baseUrl & kunci (ulang dengan QWEN_BASE_URL/QWEN_API_KEY)"
fi
if grep -q '<ISI_' "$HOME/.qwen/settings.json" 2>/dev/null; then awas "kunci API Qwen belum diisi"; fi

echo "== Setelan kinerja Qwen (ubah lewat QWEN_RETRIES / QWEN_COMPACT, atau langsung di ~/.qwen/settings.json)"
python3 - "$HOME/.qwen/settings.json" <<'PY'
import json, os, sys
p = sys.argv[1]
if not os.path.exists(p):
    sys.exit(0)
d = json.load(open(p)); ubah = []
r_env, c_env = os.environ.get("QWEN_RETRIES"), os.environ.get("QWEN_COMPACT")
for m in d.get("modelProviders", {}).get("openai", []):
    if m.get("id") == d.get("model", {}).get("name"):
        g = m.setdefault("generationConfig", {})
        if r_env or "maxRetries" not in g or g.get("maxRetries", 0) < 2:
            g["maxRetries"] = int(r_env or 3); ubah.append(f"maxRetries={g['maxRetries']}")
ctx = d.setdefault("context", {})
if c_env or "autoCompactThreshold" not in ctx:
    ctx["autoCompactThreshold"] = float(c_env or 0.5); ubah.append(f"autoCompactThreshold={ctx['autoCompactThreshold']}")
if ubah:
    json.dump(d, open(p, "w"), indent=2, ensure_ascii=False); os.chmod(p, 0o600)
    print("  ✓ " + ", ".join(ubah))
else:
    print("  • sudah diatur (nilai milikmu dipertahankan)")
PY

echo "== Blokir perintah DB berbahaya (hook jaga-db untuk Claude & Qwen, berlaku juga di --yolo)"
python3 - "$HOME/.claude/bin/jaga-db" "$HOME/.claude/settings.json:Bash;Write|Edit|MultiEdit" "$HOME/.qwen/settings.json:run_shell_command;write_file|edit|replace" <<'PY'
import json, os, sys
jaga = sys.argv[1]
for arg in sys.argv[2:]:
    p, matcher = arg.rsplit(":", 1)
    d = json.load(open(p)) if os.path.exists(p) and os.path.getsize(p) else {}
    pre = d.setdefault("hooks", {}).setdefault("PreToolUse", [])
    mau = [{"matcher": m, "hooks": [{"type": "command", "command": jaga, "timeout": 60}]} for m in matcher.split(";")]
    if all(h in pre for h in mau):
        print(f"  • sama: {p.replace(os.path.expanduser('~'), '~')}"); continue
    pre[:] = mau + [h for h in pre if "jaga-db" not in json.dumps(h)]
    os.makedirs(os.path.dirname(p), exist_ok=True)
    mode = os.stat(p).st_mode & 0o777 if os.path.exists(p) else 0o600
    t = p + ".kit-tmp"; json.dump(d, open(t, "w"), indent=2, ensure_ascii=False); os.chmod(t, mode); os.replace(t, p)
    print(f"  ✓ hook jaga-db ({matcher}) → {p.replace(os.path.expanduser('~'), '~')}")
PY

echo "== Antigravity / agy (pemeriksa bawaan; lewati seluruh langkah ini: AGY=0 ./install.sh)"
# cek_agy: 0 = siap · 2 = belum login · 1 = gagal lain. agy yang belum login menunggu login sampai
# batas waktu, jadi stderr diawasi dan proses dihentikan begitu ia meminta login.
cek_agy() {
  local err out pid n=0 rc=1
  err=$(mktemp); out=$(mktemp)
  agy -p "Jawab: OK" --output-format json --print-timeout 50s </dev/null >"$out" 2>"$err" &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if grep -qE 'Authentication required|Please visit the URL to log in|Waiting for authentication' "$err"; then
      pkill -P "$pid" 2>/dev/null || true; kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true
      rm -f "$err" "$out"; return 2
    fi
    sleep 1; n=$((n+1))
    (( n > 60 )) && { kill "$pid" 2>/dev/null || true; break; }
  done
  wait "$pid" 2>/dev/null || true
  grep -q '"status":"SUCCESS"' "$out" && rc=0
  rm -f "$err" "$out"; return $rc
}
if [[ "${AGY:-1}" == 0 ]]; then
  info "dilewati (AGY=0) — pemeriksa memakai Qwen"
else
  export PATH="$HOME/.local/bin:$PATH"
  if ! command -v agy >/dev/null; then
    if command -v curl >/dev/null; then
      info "agy belum ada — memasang lewat skrip resmi antigravity.google/cli/install.sh"
      if curl -fsSL https://antigravity.google/cli/install.sh | bash; then hash -r; fi
    else
      awas "curl tidak ada — agy tak bisa dipasang otomatis"
    fi
  fi
  if ! command -v agy >/dev/null; then
    awas "agy tidak terpasang — pemeriksa otomatis memakai Qwen"
  else
    ok "agy $(agy --version 2>/dev/null | head -1)"
    [[ ":$PATH:" == *":$HOME/.local/bin:"* ]] && ! grep -qs '.local/bin' "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.profile" \
      && awas "tambahkan ke ~/.zshrc / ~/.bashrc: export PATH=\"\$HOME/.local/bin:\$PATH\""
    if [[ "$(uname -s)" == Linux && -z "${DBUS_SESSION_BUS_ADDRESS:-}" ]]; then
      if command -v dbus-launch >/dev/null; then
        export $(dbus-launch) && info "D-Bus sesi dijalankan untuk keyring agy (dbus-launch)"
      else
        awas "Linux tanpa D-Bus sesi: agy menyimpan login di keyring (Secret Service). Bila login tak bertahan:"
        awas "  sudo apt install -y dbus-x11 gnome-keyring  (lalu jalankan ulang ./install.sh)"
      fi
    fi
    st=0; cek_agy || st=$?
    if [[ $st == 0 ]]; then
      ok "agy sudah login & siap — dipakai sebagai pemeriksa bawaan"
    elif [[ $st == 2 && -t 0 && -t 1 ]]; then
      echo
      info "agy belum login. Sekarang agy dibuka untuk login Google:"
      info "  1) salin URL accounts.google.com yang muncul → buka di browser laptop → login akun Antigravity"
      info "  2) tempel kode yang ditampilkan halaman itu ke terminal ini, Enter"
      info "  3) setelah agy siap (atau selesai pengaturan awal), ketik /exit untuk kembali ke installer"
      echo
      agy || true
      st=0; cek_agy || st=$?
      if [[ $st == 0 ]]; then ok "agy login berhasil — dipakai sebagai pemeriksa bawaan"
      else awas "agy masih belum siap (kode $st) — pemeriksa memakai Qwen; ulangi kapan saja: ./install.sh atau jalankan 'agy'"; fi
    elif [[ $st == 2 ]]; then
      awas "agy belum login (installer berjalan tanpa terminal) — jalankan 'agy' sekali lewat SSH untuk login; sementara itu pemeriksa = Qwen"
    else
      awas "agy gagal diuji (kuota/jaringan?) — pemeriksa otomatis memakai Qwen bila gagal saat dipakai"
    fi
  fi
fi

[[ -d "$CAD" ]] && info "versi lama dicadangkan di ${CAD/#$HOME/~}"

if [[ "${1:-}" == --uji ]]; then
  echo "== Uji pembungkus (qwen palsu)"
  "$KIT/uji.sh"
fi
echo "Selesai. Buka sesi Claude Code baru agar CLAUDE.md & status line terbaca."
