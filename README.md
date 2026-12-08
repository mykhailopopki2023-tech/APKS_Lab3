# Лабораторна робота №3: протокол I²C

Варіант 17: I²C, VHDL-2008. Реалізація та команди нижче розраховані на GHDL 6.1.0 у PowerShell.

## Структура

```text
docs/task3.pdf                 Методичні вказівки
work-obj08.cf                  Робоча бібліотека GHDL
src/i2c_clock_divider.vhd      Генератор clock-enable tick
src/i2c_tx.vhd                 Передавання адреси, біта R/W і байта запису
src/i2c_rx.vhd                 Приймання одного байта та завершальний NACK
src/i2c_master.vhd             Інтерфейс команд, подільник і об'єднання ліній open-drain
tb/tb_i2c_clock_divider.vhd    Перевірка частоти tick
tb/i2c_slave_model.vhd         Модель зовнішнього I²C-пристрою
tb/i2c_tb.vhd                  Інтеграційні перевірки master і slave
sim/tb_i2c_clock_divider.vcd   VCD тесту подільника
sim/tb_i2c_master.vcd          VCD інтеграційного тесту
sim/tb_smoke.vcd               Наявний до цієї роботи VCD, не використовувався
```

## Параметри й інтерфейс

- Системний такт: 50 МГц; частота SCL: 100 кГц (Standard-mode).
- `i2c_clock_divider` генерує імпульс `tick` кожні 250 тактів системного CLK: інтервал 5 мкс, тобто половина періоду SCL.
- Master приймає команду за фронтом `start` і фіксує `address`, `read_mode`, `data_in`. `busy` вказує на активну транзакцію, `done` — на завершення, `ack_error` — на NACK від slave.
- Для читання `data_out` оновлюється прийнятим байтом, `data_valid` формує імпульс готовності. Після одного байта master відпускає SDA на дев'ятому такті (NACK), потім формує STOP.
- `scl` і `sda` — двонаправлені лінії open-drain: контролер тягне їх до нуля або відпускає у `'Z'`. Зовнішні підтягувальні резистори потрібні в апаратурі; тестовий стенд моделює їх слабким `'H'`.
- Верхній рівень реалізує одну транзакцію з одним байтом. Повторний START, багатобайтна передача й арбітраж кількох master не входять до цієї версії. TX/RX чекають, доки SCL фактично стане високим, але clock stretching окремо не тестувався.

## Модулі та FSM

`i2c_tx` формує START, передає адресу та R/W MSB first, перевіряє ACK, передає один байт у режимі запису та завершує транзакцію STOP. Для читання після ACK адреси передає керування приймачу.

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> START_HOLD: start
    START_HOLD --> ADDRESS_LOW: tick
    ADDRESS_LOW --> ADDRESS_HIGH: tick
    ADDRESS_HIGH --> ADDRESS_LOW: наступний біт
    ADDRESS_HIGH --> ADDRESS_ACK_LOW: передано 8 біт
    ADDRESS_ACK_LOW --> ADDRESS_ACK_HIGH: tick
    ADDRESS_ACK_HIGH --> DATA_LOW: ACK, запис
    ADDRESS_ACK_HIGH --> WAIT_READ: ACK, читання
    ADDRESS_ACK_HIGH --> STOP_LOW: NACK
    DATA_LOW --> DATA_HIGH: tick
    DATA_HIGH --> DATA_LOW: наступний біт
    DATA_HIGH --> DATA_ACK_LOW: передано 8 біт
    DATA_ACK_LOW --> DATA_ACK_HIGH: tick
    DATA_ACK_HIGH --> STOP_LOW: ACK або NACK
    WAIT_READ --> STOP_LOW: байт прийнято
    STOP_LOW --> STOP_HIGH: tick
    STOP_HIGH --> STOP_RELEASE: SCL high, tick
    STOP_RELEASE --> IDLE: tick / done
```

`i2c_rx` приймає 8 бітів MSB first, видає байт і `data_valid`, а для однобайтового читання відпускає SDA, щоб master передав NACK.

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> BIT_LOW: start від TX
    BIT_LOW --> BIT_HIGH: tick
    BIT_HIGH --> BIT_LOW: біт 7..1
    BIT_HIGH --> NACK_LOW: біт 0 / data_valid
    NACK_LOW --> NACK_HIGH: tick
    NACK_HIGH --> IDLE: SCL high, tick / done
```

`i2c_master` фіксує команду, запускає подільник і TX, підключає RX для читання та об'єднує сигнали `drive_low`. `i2c_slave_model` розбирає адресу й дані, формує ACK/NACK, передає тестовий байт і фіксує STOP.

## Компіляція та запуск тестів

Відкрийте PowerShell у корені проєкту й виконайте команди послідовно:

```powershell
$ghdl = 'C:\Users\gmixa\Downloads\ghdl-mcode-6.1.0-ucrt64\bin\ghdl.exe'
& $ghdl -a --std=08 src\i2c_clock_divider.vhd src\i2c_tx.vhd src\i2c_rx.vhd src\i2c_master.vhd tb\tb_i2c_clock_divider.vhd tb\i2c_slave_model.vhd tb\i2c_tb.vhd
if ($LASTEXITCODE -ne 0) { throw 'GHDL analysis failed' }
& $ghdl -e --std=08 tb_i2c_clock_divider
if ($LASTEXITCODE -ne 0) { throw 'Divider elaboration failed' }
& $ghdl -e --std=08 i2c_tb
if ($LASTEXITCODE -ne 0) { throw 'I2C elaboration failed' }
& $ghdl -r --std=08 tb_i2c_clock_divider --assert-level=error --stop-time=31us --vcd=sim\tb_i2c_clock_divider.vcd
if ($LASTEXITCODE -ne 0) { throw 'Divider test failed' }
& $ghdl -r --std=08 i2c_tb --assert-level=error --stop-time=5ms --vcd=sim\tb_i2c_master.vcd
if ($LASTEXITCODE -ne 0) { throw 'I2C master test failed' }
```

Успішний запуск подільника друкує `Clock divider simulation completed`. Інтеграційний тест друкує `I2C master tests passed: write ACK, address NACK, data NACK, read and STOP`.

## Результати перевірки

- Подільник: інтервал між `tick` перевіряється assert-ом як 5 мкс; стенд додатково перевіряє шість імпульсів і відсутність `tick` після вимкнення.
- I²C: перевіряються запис `0x3C` з ACK, NACK адреси, NACK даних, читання `0xA6`, NACK від master після прочитаного байта й STOP у кожній завершеній транзакції.
- Час: тестовий монітор перевіряє 5 мкс між активними переходами SCL.
- VCD: `sim/tb_i2c_clock_divider.vcd` і `sim/tb_i2c_master.vcd`. Для перегляду відкрийте їх у GTKWave; корисні сигнали: `clk`, `tick`, `scl_preview`, `scl`, `sda`, `start`, `busy`, `done`, `ack_error`, `data_in`, `data_out`, `data_valid`, `address_seen`, `received_data`, `stop_count`.
- Обидва стенди пройшли GHDL 6.1.0 (`--std=08`, `--assert-level=error`). GTKWave було запущено з VCD `sim/tb_i2c_master.vcd`; часову діаграму візуально не перевіряв.
- Синтез для конкретної FPGA та звіт LUT/Flip-Flops/Fmax не надані: цільову ПЛІС і засіб синтезу не задано.
