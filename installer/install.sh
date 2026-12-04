#!/usr/bin/env bash
# Установщик ИИ-помощника (Hermes Agent) для интенсива HC7 — macOS и Linux.
# Запуск:  HC7_KEY=sk-... bash install.sh
# Что делает: ставит Hermes закреплённой версии с GitHub (сайт Hermes из России закрыт),
# подключает модель через ключ интенсива, кладёт характер, навыки и демо-файлы,
# проверяет связь. Повторный запуск безопасен.
set -euo pipefail

HERMES_COMMIT="a6d60eda2aa6d0bf59189a79647ca8e35600a141"   # Hermes v0.23.6, проверен 04.12.2026
SITE="https://hardcoding.proaicommunity.online/hermes/setup"
BASE_URL="https://api.unorouter.com/v1"
MODEL="gpt-6.2-sol"
WORK="$HOME/HermesWork"

say()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
ok()   { printf '    OK: %s\n' "$*"; }
die()  { printf '\nОШИБКА: %s\n' "$*" >&2; printf 'HC7_RESULT=FAIL step=%s\n' "${STEP:-?}"; exit 1; }
trap 'die "команда упала на шаге «${STEP:-?}» (строка $LINENO)"' ERR

STEP="проверка компьютера"
say "1/7 Проверяю компьютер"
OS="$(uname -s)"; ARCH="$(uname -m)"
case "$OS" in
  Darwin) VER="$(sw_vers -productVersion)"; ok "macOS $VER ($ARCH)"
          [ "${VER%%.*}" -ge 13 ] || die "нужна macOS 13 или новее, у вас $VER";;
  Linux)  ok "Linux ($ARCH)"
          if command -v ldconfig >/dev/null && ! ldconfig -p 2>/dev/null | grep -q 'libatomic.so.1'; then
            die "не хватает системной библиотеки libatomic1 (нужна для Node.js). Поставьте её: sudo apt-get install -y libatomic1 — и запустите установку снова"
          fi;;
  *)      die "этот скрипт для macOS и Linux. Для Windows — install-win.ps1";;
esac
FREE_GB=$(df -Pk "$HOME" | awk 'NR==2{print int($4/1048576)}')
[ "$FREE_GB" -ge 5 ] || die "мало места на диске: свободно ${FREE_GB} ГБ, нужно от 5 ГБ"
ok "свободно ${FREE_GB} ГБ"
command -v curl >/dev/null || die "нет программы curl"

STEP="проверка ключа"
say "2/7 Проверяю ключ интенсива"
KEY="${HC7_KEY:-}"
if [ -z "$KEY" ] && [ -t 0 ]; then read -r -s -p "Вставьте ключ интенсива (sk-...): " KEY; echo; fi
KEY="$(printf '%s' "$KEY" | tr -d '[:space:]')"
case "$KEY" in sk-*) ;; *) die "ключ не задан или не похож на ключ (должен начинаться с sk-). Возьмите его в закрепе группы интенсива";; esac
CODE=$(curl -s -o /dev/null -w '%{http_code}' -m 30 -H "Authorization: Bearer $KEY" "$BASE_URL/models" || true)
[ "$CODE" = "200" ] || die "ключ не принят (ответ $CODE). Проверьте, что скопировали его целиком"
ok "ключ работает"

STEP="установка Hermes"
say "3/7 Ставлю Hermes (5–15 минут, ничего не закрывайте)"
TMP="$(mktemp -d)"
curl -fsSL -m 120 "https://raw.githubusercontent.com/NousResearch/hermes-agent/$HERMES_COMMIT/scripts/install.sh" -o "$TMP/hermes-install.sh" \
  || curl -fsSL -m 120 "$SITE/mirror/hermes-install.sh" -o "$TMP/hermes-install.sh" \
  || die "не скачался установщик Hermes ни с GitHub, ни с зеркала"
bash "$TMP/hermes-install.sh" --skip-setup --commit "$HERMES_COMMIT" --skip-browser --skip-computer-use
export PATH="$HOME/.local/bin:$PATH"
command -v hermes >/dev/null || die "Hermes поставился, но команда hermes не найдена"
ok "$(hermes --version 2>/dev/null | head -1)"

STEP="подключение модели"
say "4/7 Подключаю модель"
hermes config set model.provider custom >/dev/null
hermes config set model.base_url "$BASE_URL" >/dev/null
hermes config set model.default "$MODEL" >/dev/null
hermes config set model.key_env CUSTOM_API_KEY >/dev/null
ENVF="$(hermes config env-path | tail -1)"
mkdir -p "$(dirname "$ENVF")"; touch "$ENVF"; chmod 600 "$ENVF"
grep -v '^CUSTOM_API_KEY=' "$ENVF" > "$ENVF.tmp" || true
printf 'CUSTOM_API_KEY=%s\n' "$KEY" >> "$ENVF.tmp"; mv "$ENVF.tmp" "$ENVF"; chmod 600 "$ENVF"
ok "модель $MODEL, ключ сохранён в настройках Hermes"

STEP="характер и навыки"
say "5/7 Кладу характер помощника, навыки и примеры"
HHOME="$(dirname "$(hermes config path | tail -1)")"
curl -fsSL -m 120 "$SITE/hc7-kit.tar.gz" -o "$TMP/kit.tar.gz" || die "не скачался комплект навыков с $SITE"
mkdir -p "$TMP/kit"; tar -xzf "$TMP/kit.tar.gz" -C "$TMP/kit"
[ -f "$HHOME/SOUL.md" ] && [ ! -f "$HHOME/SOUL.md.original" ] && cp "$HHOME/SOUL.md" "$HHOME/SOUL.md.original"
cp "$TMP/kit/SOUL.md" "$HHOME/SOUL.md"
mkdir -p "$HHOME/skills/hc7"; cp -R "$TMP/kit/skills/hc7/." "$HHOME/skills/hc7/"
mkdir -p "$WORK/vhod" "$WORK/rezultat"
for f in "$TMP/kit/demo/"*; do [ -e "$WORK/vhod/$(basename "$f")" ] || cp "$f" "$WORK/vhod/"; done
ok "навыки: $(ls "$HHOME/skills/hc7" | tr '\n' ' ')"
ok "рабочая папка: $WORK (vhod — что дать помощнику, rezultat — что он сделал)"

STEP="проверка связи"
say "6/7 Проверяю связь с моделью"
ANS="$(cd "$WORK" && hermes chat -Q -q 'Проверка связи. Ответь ровно одним словом: ГОТОВ' 2>&1 | tail -5 || true)"
printf '%s\n' "$ANS" | grep -qE 'ГОТОВ|Готов|готов' || { printf '%s\n' "$ANS"; die "модель не ответила как ожидалось"; }
ok "помощник ответил"

STEP="итог"
say "7/7 Готово"
hermes doctor >/dev/null 2>&1 && ok "hermes doctor без ошибок" || echo "    (hermes doctor показал замечания — для интенсива это не мешает)"
rm -rf "$TMP"
cat <<EOF

Всё установлено.
  Запуск помощника:  откройте Терминал и напишите  hermes
  Рабочая папка:     $WORK
  Первый шаг:        напишите помощнику «Давай познакомимся»
EOF
echo "HC7_RESULT=OK"
