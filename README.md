# Unstable SMP Hunter — 40-part loader

Полный читаемый исходник разрезан на 40 частей (по строкам, без разрыва внутри строк).
Загрузчик тянет части последовательно, по одной, с `task.wait(0.04)` между ними —
загрузка плавная и не блокирует кадр. Прогресс показывается полоской в PlayerGui.

## Запуск

Одна строка в executor:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/dimokayt-ai/UnstableSMPHunter-40parts/main/loader.lua"))()
```

## Структура

- `loader.lua` — загрузчик (40 запросов + concat + loadstring).
- `parts/part01.lua` … `part40.lua` — куски исходника.

Исходник: публичный репозиторий `Hjgyhfyh/Sigmatik-scripts`, файл
`[THROWING DISC!] Unstable SMP FFA.lua`. Это кандидат на исходник: упаковка
отличается от luaprotect-билда, тождество бит-в-бит не доказано.
