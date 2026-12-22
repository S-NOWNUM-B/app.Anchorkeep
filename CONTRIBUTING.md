# Как участвовать в Anchorkeep

Перед работой прочитай [`CLAUDE.md`](CLAUDE.md), [`docs/PRD.md`](docs/PRD.md), [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) и [`docs/BACKLOG.md`](docs/BACKLOG.md).

## Команда

| Участник | Роль | Зона ответственности |
|---|---|---|
| Aliar | Core | `core/crypto`, `core/vault`, хранение, безопасность, CI |
| Bekzat | UI | Flutter-экраны, дизайн-система, адаптивность, навигация |
| Stas (SNOWNUMB) | Chain | Anchor-программа `vault_registry`, `core/solana`, CI программы |

## Окружение

| Инструмент | Версия | Зачем |
|---|---|---|
| Flutter | stable | `app/` |
| Android SDK | API 26+ | сборка и проверка на Android |
| Rust | stable (через `rustup`) | `program/` |
| Solana CLI | см. `program/Anchor.toml` | devnet, локальный валидатор |
| Anchor | через `avm`, версия из `program/Anchor.toml` | сборка и тесты программы |

- Программу собираем только на macOS, Linux или WSL (на «голом» Windows Anchor не поддерживается).
- Windows-сборку приложения (`flutter build windows`) — только на Windows.
- Версии Anchor/Solana CLI не выбираем сами: берём из `program/Anchor.toml`.

## Задачи

- Трекер — **Linear**, team **MAIN**, ID вида `MAIN-12`.
- В заголовке задачи — ID из бэклога: `[AK-12] Экран Unlock`.
- GitHub Issues — только для багов и предложений извне; рабочие задачи живут в Linear.
- Одна задача = один законченный коммит в `dev`.

## Ветки

На GitHub только две ветки:

| Ветка | Для чего | Как попадает код |
|---|---|---|
| `dev` | рабочая ветка, в ней ведётся разработка | push после локальных проверок |
| `main` | релиз | только PR `dev → main`, решает владелец проекта |

- Работаешь локально в `dev`. Параллельные задачи делай в отдельных локальных ветках (удобно через `git worktree`) формата `<type>/MAIN-<N>-<short-name>` (`feat`, `fix`, `docs`, `chore`, `refactor`), `short-name` — kebab-case на английском.
- Локальные ветки на GitHub не публикуются: готовую работу вливай в `dev` и пушь `dev`.
- Нужна ещё одна ветка на GitHub — скажи владельцу проекта, создаёт её только он.
- Чужую работу не правь и не перезаписывай: изменения предлагай комментарием или отдельным коммитом.
- После влития в `dev` убери за собой: `git branch -d <ветка>`, `git worktree remove <путь>`, `git fetch --prune`.

## Коммиты

[Conventional Commits](https://www.conventionalcommits.org/ru/v1.0.0/):

```
type(scope): описание

Необязательное тело: что и зачем.

Refs: MAIN-12
```

- `type`: `feat`, `fix`, `docs`, `style`, `refactor`, `test`, `chore`, `perf`, `build`, `ci`.
- `scope` — реальная область: `app`, `crypto`, `vault`, `solana`, `program`, `ui`, `ci`, `docs`.
- Footer: `Refs: MAIN-12` (связь) или `Closes MAIN-12` (закрывает задачу).
- Пример: `feat(crypto): добавил обёртку vault key через AES-256-GCM`.

## История — линейная

- Обновляйся через `git fetch origin && git rebase origin/dev`, не через merge. Локальную ветку влей в `dev` fast-forward (`git merge --ff-only`).
- Merge-коммиты в `dev` не создаём; PR `dev → main` вливаем через **squash** или **rebase merge**.
- `git push --force-with-lease` — только в свою локальную ветку до влития. В `dev` и `main` — никогда.

## Как собирать изменения

- **Один коммит — один смысл.** Не смешивай задачи, рефакторинг и переименования. Ориентир — до ~500 строк диффа без сгенерированных файлов и lock; больше — дроби.
- **Законченный срез.** Промежуточные коммиты («wip», «правки») перед влитием в `dev` схлопни; правки по ревью добавляй в тот же срез, а не цепочкой `fix`.
- **Перед push в `dev`:** `flutter analyze`, `dart format --set-exit-if-changed .`, `flutter test` (для `program/` — Anchor-тесты), нет секретов и TODO без тикета.
- **Зависимая работа:** дождись влития нужной части в `dev` и бери её оттуда, а не копируй чужие изменения.

## Pull Request в `main`

- В `main` попадает только PR `dev → main`; открывает и вливает его владелец проекта.
- Заполни [шаблон PR](.github/PULL_REQUEST_TEMPLATE.md): что вошло, проверки с результатом, что не проверено, новые зависимости с причиной.
- Нужен **≥ 1 апрув** другого участника и **зелёный CI**. Владелец проекта может влить PR без апрува, но не без CI. Это включено защитой ветки `main`: обязательные проверки — `app-ok` (ci-app) и `program-ok` (ci-program). Они запускаются на каждом PR; сборки и тесты области пропускаются, если PR её не трогает.
- Пока PR `dev → main` открыт, всё, что попадёт в `dev`, уйдёт в релиз: пушь в `dev` по согласованию.
- UI-изменения — со скриншотами Android и Windows.

## Definition of Done

Из [`CLAUDE.md`](CLAUDE.md):

- `flutter analyze` и `flutter test` зелёные, Anchor-тесты зелёные.
- Фича проверена вручную на Android **и** Windows (если затрагивает UI/платформу).
- Нет TODO без тикета, нет секретов в диффе.
- Тесты обязательны для `core/crypto`, `core/vault`, `core/solana` и Anchor-программы.

## Локальные проверки

```bash
# Приложение
cd app
flutter pub get
flutter analyze
dart format --set-exit-if-changed .
flutter test

# Интеграционные тесты core/solana против devnet (без переменных пропускаются,
# в CI не запускаются): ANCHORKEEP_DEVNET=1 — чтение, нужна только сеть;
# ANCHORKEEP_DEVNET_KEYPAIR — запись, нужен кошелёк с devnet-SOL
ANCHORKEEP_DEVNET=1 ANCHORKEEP_DEVNET_KEYPAIR=~/.config/solana/id.json \
  flutter test test/core/solana/vault_registry_devnet_test.dart

# Программа (macOS / Linux / WSL)
cd program
anchor build && anchor test --validator legacy
```

## Зависимости

- Добавляй только через `flutter pub add <pkg>` (или `cargo add` в `program/`), версии не придумывай.
- Каждую новую зависимость упомяни в PR: зачем нужна и почему не хватает существующих.
- Без причины зависимости не добавляем.

## Безопасность

Полные правила — в [`CLAUDE.md`](CLAUDE.md#правила-безопасности-жёсткие). Коротко:

- Мастер-пароль, ключи и расшифрованные данные не попадают на диск, в логи, `print`, аналитику и краш-репорты.
- Каждое шифрование AES-GCM — новый случайный 12-байтный nonce.
- Только стойкий ГСЧ и примитивы из `cryptography`; своей криптографии нет.
- Запись vault-файла атомарная: `vault.tmp` → `fsync` → `rename`.
- Ключи, `.env`, keypair-файлы Solana — не коммитим. Нашёл секрет в коде — остановись и сообщи.
- В блокчейн — только публичный ключ, `vault_id`, версия и SHA-256 файла.

Уязвимости сообщай приватно — см. [`SECURITY.md`](SECURITY.md).

## ADR

Architecture Decision Record пишем, когда решение:

- меняет криптосхему, формат vault или контракт программы;
- выбирает библиотеку/инструмент с долгими последствиями;
- фиксирует trade-off, о котором спросят на защите.

Где: `docs/adr/NNNN-title.md` по шаблону [`docs/adr/0000-template.md`](docs/adr/0000-template.md). Список — в [`docs/adr/README.md`](docs/adr/README.md). ADR идёт отдельным PR со scope `docs` или вместе с кодом, который его реализует.

## Лицензия

Проект распространяется под [GPL-3.0-or-later](LICENSE). Отправляя вклад, ты соглашаешься, что он лицензируется на тех же условиях. CLA не требуется.

В новых файлах можно указывать заголовок:

```dart
// SPDX-License-Identifier: GPL-3.0-or-later
```

## Кодекс поведения

Участвуя в проекте, соблюдай [Code of Conduct](CODE_OF_CONDUCT.md).
