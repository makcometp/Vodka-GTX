Vodka-GTX — Стабильный фикс бликов и белого засвета в зданиях (GTX 1660 / non-DXR)
====================================================================================

ЧТО ИСПРАВЛЕНО В ЭТОЙ ВЕРСИИ:
1. Убран авто-запуск `soft-bvh` на GTX (именно он вызывал зависание GPU 5+ сек,
   ошибку `DXGI_ERROR_DEVICE_HUNG 0x887A0006` и сбой `0xC0000005` на GTX 1660 SUPER).
   По умолчанию снова активен стабильный и быстрый `LARP_RT=gtx-miss` (~46 FPS с XeSS FG).
2. Режим отражений по умолчанию для `gtx-miss` очищен (`off` + `reflection_quality=low`):
   пропускаются не только RT-отражения, но и альфа-resolve (`TemporalResolve1_Alpha`,
   `CS_RayPrePass_Alpha`), убирая красно-зелёную мозаику на стёклах, зеркалах и пакетах,
   оставляя чистые растровые cubemap-отражения и SSR на воде.
3. Исправлена утечка прямого солнца сквозь крыши в пробы освещения:
   в `rayquery.rs` для `IrradianceCache_ShadowTrace` (`5f13c9550dc4ab39`) и
   `IrradianceCache_ShadowTrace_WithFar` (`f607780aa8e502d0`) под `gtx-miss`
   возвращается затенение (`0.0`), а не открытое солнце (`0.5`).
4. Откалиброваны sidecar-шейдеры `shader-replace/gtx-miss/` для GI-семплеров
   `2dc364df5d3278b8.compute.hlsl` (opaque) и `940c2635dc1312f4.compute.hlsl` (SSS/translucent):
   - поднимают проваленные в чёрный тени в `diffExposed` (ПОСЛЕ `* hfTint` и ДО `* expCur.y`),
     поэтому тени под навесами/машинами не проваливаются в `(1,1,1)`, а закрытые комнаты
     не пересвечиваются при высокой автоэкспозиции;
   - мягко сжимают sky-miss засветку (`PreserveGtxSpecularGlare`), убирая «пластиковый» вид
     и сохраняя живые блики и лучи света;
   - `apps/larp/build.rs` проверяет хэш содержимого (`.vodka-stamps/`), поэтому распаковка
     ZIP поверх старой сборки всегда гарантированно пересобирает `.dxil`.
5. Авто-инвалидация кэша пайплайнов (`pipeline/manifest.rs`):
   при переключении режимов удалять папку `cache/` вручную не требуется.

КАК СОБРАТЬ И УСТАНОВИТЬ (ВАЖНО!):
Вариант 1 — Полная сборка (рекомендуется, всё соберётся и скопируется само):
  .\scripts\build-release.ps1 -AllowDirty -SkipInstaller
  После сборки скопируйте содержимое `dist\vodka-win64\` в вашу папку Vodka (например `F:\Vodka\`).

Вариант 2 — Быстрая сборка через Cargo:
  cargo build --release -p larp
  ОБЯЗАТЕЛЬНО скопируйте в папку с игрой (например `F:\Vodka\`):
  1) `target\release\vodka.exe` -> `F:\Vodka\vodka.exe`
  2) `target\shader-replace\gtx-miss\` -> `F:\Vodka\shader-replace\gtx-miss\`
     (внутри 2 файла: `2dc364df5d3278b8.compute.dxil` и `940c2635dc1312f4.compute.dxil`)

  Если скопировать только `vodka.exe` без папки `shader-replace\gtx-miss\`, игра всё равно
  запустится без вылетов (сработают пункты 1-3), но для полного устранения засвета на
  пакетах/стекле/металле нужна папка `shader-replace\gtx-miss\`.

ЛАУНЧЕРЫ (.bat):
- `run-vodka-gtx.bat`                — Рекомендуемый (gtx-miss + ssr-only + фикс GI-проб)
- `run-vodka-gtx-ssr-only.bat`       — Явный режим ssr-only (то же самое)
- `run-vodka-gtx-no-reflections.bat` — Отключить и SSR-отражения (`off`), если нужен максимум чистоты
- `run-vodka-gtx-raw.bat`            — Оригинальный gtx-miss без митигации (для сравнения)
- `run-vodka-gtx-soft-bvh.bat`       — Только для тестов (вызывает TDR 0x887A0006 на GTX 1660 SUPER)
