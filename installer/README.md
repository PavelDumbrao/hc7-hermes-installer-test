# Установщик ИИ-помощника HC7 (Hermes через OpenCode)

Сделано 04.12.2026. Файлы лежат на сайте: `https://hardcoding.proaicommunity.online/hermes/setup/`
(на Hostinger: `/opt/hardcoding-site/site/hermes/setup/`, отдаются как текст — блок `location ^~ /hermes/setup/` в `/opt/hardcoding-site/nginx.conf`, бэкап `nginx.conf.bak-20261204-hermes-setup`).

## Что делает участник
1. Ставит OpenCode с opencode.ai (бесплатная модель DeepSeek 4.1 Flash Free).
2. Вставляет в OpenCode одну фразу (подставив ключ из закрепа группы):

```
Прочитай задание https://hardcoding.proaicommunity.online/hermes/setup/install.md и выполни его по шагам. Мой ключ интенсива: sk-...
```

3. Агент сам определяет систему, ставит Hermes, подключает ключ, кладёт характер, навыки и примеры, проверяет связь и учит первому шагу.

## Файлы
| Файл | Что это |
|---|---|
| `install.md` | задание агенту OpenCode: шаги, фоновый запуск с журналом, разбор ошибок, первое знакомство |
| `install.sh` | установщик для macOS и Linux (WSL тоже) |
| `install-win.ps1` | установщик для Windows 10/11 без WSL (UTF-8 с BOM — иначе PowerShell 5.1 ломает кириллицу) |
| `hc7-kit.tar.gz` | собирается из `kit/`: `SOUL.md`, навыки `skills/hc7/*`, примеры `demo/*` |
| `mirror/hermes-install.*` | копии официальных установщиков Hermes закреплённой версии (на случай недоступности GitHub raw) |

Пересобрать комплект: `COPYFILE_DISABLE=1 tar -czf hc7-kit.tar.gz -C kit SOUL.md skills demo` и залить `scp` в папку на сайте.

## Ключевые решения
- **Сайт Hermes из России закрыт** (`hermes-agent.nousresearch.com` и `hermes-assets.nousresearch.com` → 403 с Timeweb). Официальная однострочная команда участникам не подходит. Берём установщик с GitHub raw по закреплённому коммиту; домен Hermes у них только запасное зеркало.
- **Версия закреплена:** Hermes v0.23.6, коммит `a6d60eda2aa6d0bf59189a79647ca8e35600a141` (как на Timeweb). Менять только после проверки.
- **Модель:** `gpt-6.2-sol` через UnoRouter (`api.unorouter.com/v1`), общий ключ `HC7-Hermes` (лимит $50, до 31.12.2026). В конфиге обязательно `model.key_env: CUSTOM_API_KEY`, без него 401.
- Браузер и управление компьютером Hermes не ставим (`--skip-browser --skip-computer-use`): меньше скачивать, безопаснее в первый день.
- Рабочая папка участника: `~/HermesWork`, `vhod` — входные файлы (там примеры), `rezultat` — результаты.

## Известные риски
- Ключ участник вставляет в чат OpenCode — он уходит модели OpenCode. Ключ общий и с лимитом, это осознанный компромисс.
- Mac без Command Line Tools: всплывёт системное окно, нужно нажать «Установить» (5–15 минут).
- Windows: антивирус может удалить `uv.exe` (ложная тревога, описано в `install.md`).
- Проверено: см. раздел «Тесты» ниже.

## Тесты
| Дата | Где | Что | Итог |
|---|---|---|---|
| 04.12 | HF Jobs, чистая Ubuntu 24.04, домены nousresearch.com заблокированы через /etc/hosts | `install.sh` с сайта, пользователь без root | **OK** за 3 мин 17 с; первый прогон упал без `libatomic1` (в голом образе её нет) — добавлена понятная проверка |
| 04.12 | там же | `hermes chat -q "Разбери планёрку"` на `demo/planerka.txt` | **OK**: файл `rezultat/Задачи_планёрка_2026-12-15.md`, 10 задач со сроками, решения, открытые вопросы, без выдумок |
| 04.12 | UnoRouter, лог ключа HC7-Hermes | установка + проверка связи + первая победа, 6 запросов | **$0.0012** |
| — | macOS (Apple Silicon / Intel) | `install.sh` | **не проверено** |
| — | Windows 10/11 | `install-win.ps1` | **не проверено** (синтаксис PowerShell не прогонялся) |
| — | OpenCode целиком по `install.md` | агент ведёт установку сам | **не проверено** |
