# Паспорт проекта — Uno_Undete

> Краткий архитектурный справочник для разработчиков и ИИ-ассистентов. Содержит структуру файлов, роли модулей, потоки данных, правила и соглашения, чтобы быстро находить нужный код и безопасно вносить правки.

---

## 1. Паспорт системы

| Параметр | Значение |
|---|---|
| **Название** | `Uno_Undete` |
| **Движок / клиент** | Godot `4.6` (`GL Compatibility`, `canvas_items`, базовое разрешение `1920×1080`) |
| **Язык клиента** | GDScript |
| **Мультиплеер** | Выделенный WebSocket relay-сервер на Node.js (`/server/server.js`) |
| **Сетевая модель** | Host-authoritative: логику матча (`GameEngine`) крутит хост комнаты и рассылает снимки состояния |
| **Локализация** | Godot `TranslationServer` + таблица `res://translations/game_translations.csv` (`en`, `ru`, расширяемая) |
| **Баланс Score Rush** | `res://score_rush_balance.json` (читается через `ScoreRushBalance`) |
| **Автозагрузка (Autoload)** | `Network` (`scripts/uno_network_relay.gd`), `AppOverlay` (`scripts/app_settings_overlay.gd`) |
| **Точка входа** | `res://menu.tscn` (`menu.gd`) |

---

## 2. Карта директорий

```text
/
├── project.godot                  # Конфигурация Godot, autoload, дисплей 1920×1080
├── score_rush_balance.json        # Числа баланса для режима Score Rush
├── card.gd                        # Модель одной карты (class_name Card)
├── menu.tscn / menu.gd            # Главное меню (Онлайн / Офлайн, выбор правил офлайн)
├── menu_online/                   # Экран создания/входа в комнату и настройки матча
│   ├── OnlineMenu.tscn
│   └── online_menu.gd
├── lobby_online/                  # Сцена онлайн-матча (наследует MatchBoardController)
│   ├── lobby_online.tscn
│   └── lobby_online.gd
├── lobby_offline/                 # Офлайн-матч и экран итогов
│   ├── game_offline.tscn / game_offline.gd
│   └── game_end_offline.tscn / game_end_offline.gd
├── scripts/
│   ├── engine/                    # Изолированные подсистемы правил игры
│   ├── network/                   # Чат и локальное хранение сессий/настроек сети
│   ├── system/                    # Локализация, звук, хранение настроек вида
│   └── *.gd                       # Контроллер стола, каталог карт, ИИ, UI-компоненты и анимации
├── server/
│   ├── server.js                  # Node.js WebSocket relay-сервер
│   ├── package.json
│   └── .gdignore                  # Чтобы Godot не импортировал сервер
├── translations/
│   └── game_translations.csv      # Единая таблица переводов (keys,en,ru)
└── assets/
    ├── sounds/                    # Звуки интерфейса/ходов
    └── textures/
        ├── backgrounds/           # Фоны стола
        └── cards/                 # SVG-элементы карт (рамка, заливка, иконки Block/Reverse/TradeLock)
```

---

## 3. Сцены и поток переходов

```text
menu.tscn (Главное меню)
  ├── Play offline ──▶ lobby_offline/game_offline.tscn ──▶ lobby_offline/game_end_offline.tscn
  └── Play online  ──▶ menu_online/OnlineMenu.tscn     ──▶ lobby_online/lobby_online.tscn ──▶ lobby_offline/game_end_offline.tscn
```

- Оба матча (`game_offline.gd` и `lobby_online.gd`) **наследуют** общий базовый контроллер `MatchBoardController` (`scripts/match_board_controller.gd`), поэтому весь стол, анимации, HUD, выдвижная история/события, торговля, крафт и режим наблюдателя работают единообразно.
- Экран итогов `game_end_offline.tscn` общий для офлайн- и онлайн-матчей (флаг `Network.last_game_was_online`). Если во время просмотра итогов хост начал новый матч, игрок автоматически перенаправляется в матч при выходе в лобби / по кнопке `Join Match!`.

---

## 4. Автозагружаемые синглтоны (Autoload)

### `Network` (`scripts/uno_network_relay.gd`, `class_name UnoNetworkRelay`)
- Управляет WebSocket-подключением к relay-серверу (`server/server.js`), комнатами (`create_room`, `join_room`, `rejoin_room`, `leave_room`), пирами, статистикой W/L, активным матчем и чатом.
- Основные сигналы: `connected_to_server`, `disconnected_from_server`, `room_created`, `room_joined`, `room_rejoined`, `peers_updated`, `peer_joined`, `peer_left`, `peer_disconnected`, `peer_reconnected`, `host_promoted`, `message_received`, `error_received`, `error_code_received`, `chat_message_received`.
- Вспомогательные модули:
  - `scripts/network/relay_chat_state.gd` (`RelayChatState`) — буфер сообщений чата и счётчики непрочитанных.
  - `scripts/network/session_prefs_store.gd` (`SessionPrefsStore`) — сохранение ника, URL сервера, настроек комнаты и данных активного матча для переподключения.

### `AppOverlay` (`scripts/app_settings_overlay.gd`)
- Глобальный оверлей настроек вида, звука и языка (доступен в любой сцене через шестерёнку `SettingsGearIcon`).
- Сигналы: `card_tilt_setting_changed(enabled)`, `supercard_palette_changed(palette_id)`, `locale_changed(locale_code)`.
- Управляет фоном (цвет/картинка/яркость/блюр), 3D-наклоном карт, градиентом суперкарт, громкостью звука хода, языком, фуллскрином и Dev-галереей карт.
- Вспомогательные модули:
  - `scripts/system/appearance_store.gd` (`AppearanceStore`) — сохранение настроек вида и `locale` (`localStorage` в Web / `user://uno_appearance.cfg` на десктопе).
  - `scripts/system/locale_manager.gd` (`LocaleManager`) — реестр `SUPPORTED_LOCALES`, нормализация/детект локали, применение `TranslationServer` и fallback-загрузка `game_translations.csv` через `FileAccess.get_csv_line()`.
  - `scripts/system/sfx_manager.gd` (`SfxManager`) — воспроизведение звуков хода.

---

## 5. Игровое ядро и данные (Core / Engine)

| Файл | Класс | Ответственность |
|---|---|---|
| `card.gd` | `Card` | Модель карты: цвет, вес, `id`, флаг `is_trade_locked`, `played_by`, сериализация. |
| `scripts/card_catalog.gd` | `CardCatalog` | **Единый источник правды** по цветам (`0..5`), весам (`0..9`, `10..18`), названиям, визуальным подписям, уровням крафта `CRAFT_TIERS`, правилам стака штрафов (`can_counter_penalty`). Новые карты добавляются здесь и автоматически попадают в Dev-галерею. |
| `scripts/room_settings.gd` | `RoomSettings` | Режимы (`uno_undete`, `uno_classic`, `super_craft_undete`), командный режим (`team_mode`: `ffa` / `team_2v2`, отключает Score Rush и Super Craft в `2v2`), независимые `win_goal` (`empty_hand` / `score_rush`) и `match_format` (`elimination` / `first_out`) — работают для обеих целей, категории правил (`global` / `card`), блокировки (`locked_on`) и значения по умолчанию (`default_on`), рассадка команд/ботов онлайн (`online_team_assignments`, `online_bots_team1/2`), сериализация `to_dict`/`from_dict`. |
| `scripts/score_rush_balance.gd` | `ScoreRushBalance` | Загрузка и геттеры параметров из `score_rush_balance.json`. |
| `scripts/game_engine.gd` | `GameEngine` | Оркестратор состояния матча: колода, рынок (3 открытые карты), ходы, штрафы `+2/+4/+8`, `Reverse`/`Block` (вкл. `Reverse = Block` в 1v1), `UNO!`, победные условия, журнал `event_log`. Сигналы: `state_changed`, `trade_requested`, `trade_resolved`, `game_over`, `action_logged`. |
| `scripts/engine/opening_draft_rules.gd` | `OpeningDraftRules` | Стартовый обмен с рынком до начала игры (обратный порядок, без пополнения, защита от сброса стартовой фиолетовой карты). |
| `scripts/engine/blind_trade_rules.gd` | `BlindTradeRules` | Слепой обмен незаблокированными картами, жетон возврата (`Return trade`, перезарядка за 5 своих ходов или принятие обмена). |
| `scripts/engine/deck_craft_rules.gd` | `DeckCraftRules` | Счётчик фиолетовых карт, накопление стека крафта (3 карты) и выбор суперкарты по сумме весов. |
| `scripts/engine/score_rush_rules.gd` | `ScoreRushRules` | Подсчёт очков Score Rush: база по типу карты, множитель комбо (ход с рынка не сбрасывает множитель; сбрасывают только пас и пенальти), серия доминации, бонус за пустую руку (`70`), очередь `recent_score_events` для всплывающих цифр. |
| `scripts/engine/team_2v2_rules.gd` | `Team2v2Rules` | Логика командного режима `2v2`: две центральные стопки (`L`/`R`), капитан и выбор стопки с запоминанием, привязка штрафа к последнему ходившему в стопку, `Block` на 1 ход (автопропуск при двух блоках), `Reverse` меняет капитанов / порядок Призрака, одноразовый `Swap Ally` за ход команды, механика Призрака (`max 3` карты, сброс карты вниз колоды при обмене), переход `1v2 → 1v1`, перенос/сброс штрафов и условия победы. |
| `scripts/engine/game_state_serializer.gd` | `GameStateSerializer` | Полная сериализация/десериализация снимка `GameEngine` (включая `team_piles` и показ руки тиммейта только союзнику) для синхронизации по сети и миграции хоста. |
| `scripts/uno_bot_ai.gd` | `UnoBotAI` | Логика принятия решений для ботов (ходы, рынок, выбор цвета, стартовый обмен, слепой обмен, крафт, цели суперкарт, а также выбор стопки, обмен с союзником и поведение Призрака в `2v2`). |

---

## 6. Справочник карт и режимов

### Коды цветов (`CardCatalog`)
- `0` — Wild, `1` — Red, `2` — Blue, `3` — Green, `4` — Yellow, `5` — Purple.

### Веса специальных и суперкарт (`CardCatalog`)
- `10` — Reverse (`Rev`)
- `11` — Block
- `12` — Wild
- `13` — +2
- `14` — +4
- `15` — Change Hands *(крафт: любая сумма `<12+`)*
- `16` — Color Stack *(крафт: сумма `>= 12`)*
- `18` — Card Drop *(крафт: сумма `>= 12`)*
- `17` — +8 Wild *(крафт: сумма `>= 21`)*

### Категории правил (`RoomSettings.RULE_DEFS`)
- **Global Match Rules**: `enable_open_market`, `enable_opening_swap`, `enable_blind_trade`, `enable_stacking`, `enable_penalty_escalation`, `enable_super_craft`.
- **Card Rules**: `enable_reverse_as_block_1v1`, `enable_plus4_balance`, `instant_market_refill`.

---

## 7. Контроллер стола и UI-модули (`scripts/`)

### Главный контроллер
- `match_board_controller.gd` (`MatchBoardController`) — отрисовка руки, рынка, соперников, выбора цвета, вызова анимаций, всплывающих очков, модалок торговли/крафта/сброса, режима наблюдателя (для выбывших/победивших в `Elimination` с переключением по панелям соперников) и интеграции правой выдвижной панели.

### HUD и панели на столе (базовый экран `1920×1080`)
- `history_drawer.gd` (`HistoryDrawer`) — единая правая выдвижная панель (`x = 1506..1920` раскрыта, `89px` с правого края свёрнута, `y = 244..602`), объединяющая **Историю карт** (сверху; в `2v2` отображает две отдельные полосы `L` и `R`) и **События** (снизу). Наведение/клик по всей высоте ручки со стрелкой `<` синхронно выдвигает и осветляет обе секции; не перекрывает панель очков Score Rush (`1230..1496`).
- `team_2v2_board_ui.gd` (`Team2v2BoardUi`) — UI режима `2v2`: две центральные стопки (`L`/`R`) с мигающим кольцом выбора капитана, ником последнего ходившего, метками `+N → target` и `BLOCK`, кнопкой `Skip (Block)`, мини-рукой тиммейта над рукой игрока, кнопкой `Swap Ally` и баннером `GHOST`.
- `system_log_panel.gd` (`SystemLogPanel`) — рендер последних 5 строк `event_log` с BBCode-подсветкой ключевых слов; поддерживает режим `set_embedded(true)` внутри `HistoryDrawer`.
- `table_hud_badges.gd` (`TableHudBadges`) — счётчик следующей фиолетовой карты, локальный индикатор жетона возврата, панель очков Score Rush (`x = 1230..1496, y = 566..724`) и живая таблица лидеров по очкам прямо над ней (`x = 1230..1496, y = 408..556`).
- `opponent_panel_factory.gd` (`OpponentPanelFactory`) — сборка карточек соперников (теги `[Bot]`, `[TURN]`, `[Offline]`, `[GHOST]`, командная рамка тиммейта, `UNO!`, очки/доминация, клик для наблюдения).
- `direction_indicator.gd` (`DirectionIndicator`) — индикатор направления хода вокруг стола.
- `spectator_bar.gd` (`SpectatorBar`) — панель управления режимом наблюдателя.
- `opening_swap_banner.gd` (`OpeningSwapBanner`) — баннер стартового обмена (мгновенный автосвап при выборе карты в руке + карты на рынке).
- `online_chat_widget.gd` (`OnlineChatWidget`) — виджет чата внизу слева (изоляция наблюдателей и переключатель `TEAM` / `ALL` в `2v2`, по умолчанию `TEAM`).

### Модальные окна и виджеты
- `mode_rules_panel.gd` (`ModeRulesPanel`) — конструктор режима, условия победы, целевого счёта и правил по категориям (переиспользуется в офлайн- и онлайн-меню).
- `relay_settings_modal.gd` (`RelaySettingsModal`) — окно смены WebSocket URL relay-сервера.
- `super_craft_ui.gd` (`SuperCraftUi`) — панель стека крафта (`x = 260..690, y = 566..724`), выбор суперкарты и пикер цели для `Change Hands` / `+8 Wild`.
- `card_drop_modal.gd` (`CardDropModal`) — выбор до 3 карт для сброса при игре `Card Drop`.
- `trade_result_panel.gd` (`TradeResultPanel`) — всплывающая справа снизу панель результата последнего обмена с кнопкой возврата (`Return trade`).
- `trade_mystery_preview.gd` (`TradeMysteryPreview`) — превью входящей скрытой карты обмена.
- `trade_token_badge.gd` (`TradeTokenBadge`) — иконка/статус жетона возврата.
- `card_gallery_modal.gd` (`CardGalleryModal`) — Dev-галерея всех карт из `CardCatalog` (переключение цветов, Wild/Super, палитры градиента, 3D-наклон, тестовые металлические карты).

### Визуал, анимации и утилиты
- `card_visual_factory.gd` (`CardVisualFactory`) — фабрика визуалов карт (SVG + палитры суперкарт + интерактивные обёртки).
- `card_tilt_fx.gd` (`CardTiltFx`) — 3D-наклон карт при наведении.
- `card_slot_animator.gd` (`CardSlotAnimator`), `hand_animator.gd` (`HandAnimator`), `market_animator.gd` (`MarketAnimator`) — анимации переходов и раскладки карт в руке и на рынке.
- `score_popup_fx.gd` (`ScorePopupFx`) — вылетающие цифры очков (`+число`, комбо, крафт, доминация, бонус пустой руки).
- `turn_focus_fx.gd` (`TurnFocusFx`) — подсветка активного игрока/хода.
- `color_picker_styler.gd` (`ColorPickerStyler`) — оформление кнопок выбора цвета.
- `dev_gold_card_preview.gd` (`GoldSheetCardPreview`) — превью-карты из матового металла (только для галереи).
- `settings_gear_icon.gd` (`SettingsGearIcon`), `stat_badge_icon.gd` (`StatBadgeIcon`), `ui_utils.gd` (`UiUtils`) — векторные иконки и общие UI-хелперы.

---

## 8. Relay-сервер (`server/server.js`)

WebSocket-сервер без игровой логики карт (держит комнаты, состав игроков, хоста, последний `host_snapshot` и изоляцию чата наблюдателей).

Основные типы входящих сообщений:
- `ping` — проверка соединения.
- `create_room` / `join_room` / `rejoin_room` / `leave_room` — жизненный цикл комнаты и переподключение.
- `host_snapshot` — сохранение актуального снимка матча от хоста (для реконнекта и промоушена нового хоста).
- `relay` / `action` / `sync_state` — маршрутизация игровых сообщений между хостом и пирами.
- `record_match_result` — обновление серверной статистики побед/поражений.
- `chat` — сообщения комнаты с **серверной изоляцией наблюдателей** (сообщения от наблюдателей видят только другие наблюдатели, не активные игроки) и **командным каналом** (`channel === 'team'` в `2v2` доставляется только игрокам той же команды по `room.teams`).

Проверка синтаксиса сервера: `node --check server/server.js`.

---

## 9. Локализация (`translations/game_translations.csv`)

- Формат: `keys,en,ru` (UTF-8, английская исходная строка используется как ключ).
- В `Node`-скриптах используется `tr("...")`; в статических `RefCounted`-хелперах (`OpponentPanelFactory`, `TableHudBadges`, `ScorePopupFx`) — `TranslationServer.translate("...")`.
- Как добавить новый язык:
  1. Добавить столбец (например, `de`) в `translations/game_translations.csv`.
  2. Добавить запись `{ "code": "de", "label": "Deutsch" }` в `LocaleManager.SUPPORTED_LOCALES` (`scripts/system/locale_manager.gd`).
  3. Сделать **Reimport** CSV в Godot и подключить сгенерированный `.translation` в *Project Settings → Localization → Translations*.
- Текущее состояние: все статические и динамические UI-подписи переведены (284 ключа). Предложения внутри ленты событий `engine.event_log` пока остаются на английском (шаблонизируются отдельно при необходимости).

---

## 10. Куда лезть, если нужно поменять…

| Задача | Файлы |
|---|---|
| Добавить новую карту / эффект | `scripts/card_catalog.gd`, `scripts/card_visual_factory.gd`, `scripts/game_engine.gd` (или подмодуль в `scripts/engine/`), `scripts/uno_bot_ai.gd` |
| Изменить правило или привязку к режиму | `scripts/room_settings.gd`, `scripts/mode_rules_panel.gd`, соответствующий модуль в `scripts/engine/` |
| Покрутить цифры баланса Score Rush | `score_rush_balance.json` (логика — `scripts/engine/score_rush_rules.gd`) |
| Подвинуть элементы на игровом столе | `scripts/history_drawer.gd`, `scripts/system_log_panel.gd`, `scripts/table_hud_badges.gd`, `scripts/super_craft_ui.gd`, `scripts/trade_result_panel.gd` |
| Добавить или исправить перевод | `translations/game_translations.csv` (+ Reimport в Godot) |
| Изменить логику комнат / чата / реконнекта | `server/server.js`, `scripts/uno_network_relay.gd`, `scripts/network/` |
| Поправить поведение ботов | `scripts/uno_bot_ai.gd` |

---

## 11. Важные соглашения проекта

1. Не добавлять `if locale == ...` для переводов — все строки идут только через `translations/game_translations.csv` и `tr()` / `TranslationServer.translate()`.
2. Не дублировать логику между `lobby_online` и `lobby_offline` — общая логика стола должна жить в `MatchBoardController` и `scripts/engine/`.
3. Стараться держать `CardCatalog` единственным источником правды о картах, чтобы Dev-галерея и правила не расходились.
4. Папка `server/` содержит `.gdignore` — не удалять его, чтобы Godot не индексировал JS-файлы и `node_modules`.
5. При правке `translations/game_translations.csv` следить за количеством колонок (`3`), уникальностью ключей и совпадением плейсхолдеров (`%s`, `%d`, `%.1f`).
