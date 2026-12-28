# ScalperPro v5.01 (Fixed)

Ultra-Fast Scalper for MetaTrader 5.  
Ultra-Fast Scalper សម្រាប់ MetaTrader 5។

This repository is public. The EA and this README contain **no** account login numbers, server names, or passwords.

ឃ្លាំងនេះជាសាធារណៈ។ EA និង README នេះ **មិនមាន** លេខគណនី ឈ្មោះម៉ាស៊ីនមេ ឬពាក្យសម្ងាត់ឡើយ។

---

## English

### What `ScalperPro_v5_Fixed.mq5` is

`ScalperPro_v5_Fixed.mq5` is **Ultra-Fast Scalper v5.01 (Fixed)**, a MetaTrader 5 Expert Advisor that scalps on the M1 chart.

It reads ATR, RSI, MACD, and Bollinger Bands, then looks for a confirmed M1 pinbar before opening a trade. Position size uses `RiskPercent`. Open trades are managed with:

- Fast break-even (`UseBreakEvenFast`, `BE_Trigger_R = 0.5`, `BE_OffsetPoints = 2`)
- Dual-buffer trailing stop (`TrailType`, `TrailATRMult = 0.8`, `TrailStepPoints = 5`)
- Momentum reversal exit (`CloseOnMomentumLoss`)
- Time stop (`MaxHoldSeconds = 300`)
- 15% drawdown equity kill switch (`MaxDrawdownPercent = 15.0`)

Default execution settings:

| Input | Default | Meaning |
| --- | --- | --- |
| `MaxSpreadPoints` | `25` | Max spread in points, suitable for standard accounts |
| `SpreadAvgMult` | `1.8` | Skip entry when spread is wider than average × 1.8 |
| `RiskPercent` | `0.5` | Risk 0.5% of equity per trade |
| `MaxOpenPositions` | `1` | One position at a time |
| `MagicNumber` | `99887766` | EA identifier |
| `SlippagePoints` | `10` | Max slippage in points |

The file includes:

```mql5
#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
```

### Four bugs fixed from v5.00

1. **Indicator buffers were not series arrays.**  
   v5.00 copied ATR, RSI, MACD, and Bollinger values without `ArraySetAsSeries(..., true)`. Index `0` was then the oldest bar, so signals and trailing used stale data.  
   v5.01 sets series indexing on `buf_atr_m1`, `buf_rsi_m1`, `buf_macd_main`, `buf_macd_sig`, `buf_bb_upper`, and `buf_bb_lower`.

2. **`ManagePositions()` ran before indicators were refreshed.**  
   v5.00 could trail, break even, or exit on empty or outdated buffers.  
   v5.01 calls `RefreshIndicators()` at the start of `OnTick()`, before `ManagePositions()`.

3. **Trailing stop selected the wrong position.**  
   v5.00 called `PositionSelect(ticket)`. In MQL5, `PositionSelect()` expects a **symbol name**, not a ticket, so trailing often failed.  
   v5.01 uses `PositionSelectByTicket(ticket)` in `ApplyTrailingStop()`.

4. **M1 pinbar math could divide by zero.**  
   When a candle had `high == low`, `range1` was `0` and wick/body ratios crashed or produced invalid signals.  
   v5.01 calculates pinbar ratios only when `range1 > 0`.

### How to install and compile in MetaTrader 5

1. Open MetaTrader 5.
2. In the menu, choose **File → Open Data Folder**.
3. Open `MQL5` → `Experts`.
4. Copy `ScalperPro_v5_Fixed.mq5` into that `MQL5/Experts` folder.
5. In MetaTrader 5, open **MetaEditor** (F4), or in Navigator right-click **Expert Advisors → Refresh**.
6. Open `ScalperPro_v5_Fixed.mq5` in MetaEditor and click **Compile** (F7).
7. Confirm the Errors tab shows `0 errors`. MetaEditor then creates `ScalperPro_v5_Fixed.ex5` in the same folder.
8. Return to MetaTrader 5. In Navigator, right-click **Expert Advisors** and choose **Refresh**.
9. Open an **M1** chart for the symbol you want to test.
10. Drag **ScalperPro_v5_Fixed** onto the chart.
11. In the EA settings, keep **Allow Algo Trading** enabled, then click **OK**.

### Test on Demo first

Use a **demo account** before any live account.

1. Log in to a demo account in MetaTrader 5.
2. Attach the EA to an M1 chart.
3. Watch the Experts and Journal tabs for compile, spread, and order messages.
4. Optionally run **View → Strategy Tester**, select `ScalperPro_v5_Fixed`, choose the symbol and M1, and test on historical data.
5. Confirm spread, lot size, break-even, trailing, and the 15% kill switch behave as expected.
6. Move to a live account only after demo results are acceptable. Live spreads, slippage, and fills can differ from demo.

### Enable Algo Trading

The EA cannot send orders until algorithmic trading is allowed:

1. Click the **Algo Trading** button on the MetaTrader 5 toolbar so it is green/on.
2. Open **Tools → Options → Expert Advisors**.
3. Enable **Allow algorithmic trading**.
4. On the chart, confirm the EA icon shows a smiling face / enabled state.
5. If the icon is disabled, open the EA properties and enable **Allow Algo Trading**.

If Algo Trading is off, the EA can still read prices and indicators, but it will not open or manage trades.

### Risk note

Scalping depends on spread, commission, slippage, and broker execution. Past demo or tester results do not guarantee future profit. Use the 0.5% default risk, keep `MaxOpenPositions = 1`, and stop the EA if the 15% equity kill switch fires.

---

## ភាសាខ្មែរ

### `ScalperPro_v5_Fixed.mq5` ជាអ្វី

`ScalperPro_v5_Fixed.mq5` គឺជា **Ultra-Fast Scalper v5.01 (Fixed)** ដែលជា Expert Advisor សម្រាប់ MetaTrader 5។ វាធ្វើ scalping លើ chart M1។

EA នេះអាន ATR, RSI, MACD និង Bollinger Bands រួចរង់ចាំ pinbar លើ M1 មុនបើកការជួញដូរ។ ទំហំ lot គណនាតាម `RiskPercent`។ ពេលមាន position វាគ្រប់គ្រងដោយ៖

- Break-even លឿន (`UseBreakEvenFast`, `BE_Trigger_R = 0.5`, `BE_OffsetPoints = 2`)
- Trailing stop ប្រភេទ dual-buffer (`TrailType`, `TrailATRMult = 0.8`, `TrailStepPoints = 5`)
- បិទពេល momentum បញ្ច្រាស (`CloseOnMomentumLoss`)
- Time stop (`MaxHoldSeconds = 300`)
- Kill switch ពេល equity drawdown ដល់ 15% (`MaxDrawdownPercent = 15.0`)

តម្លៃលំនាំដើមសម្រាប់ការបញ្ជូន order៖

| Input | តម្លៃលំនាំដើម | អត្ថន័យ |
| --- | --- | --- |
| `MaxSpreadPoints` | `25` | Spread អតិបរមាជា points សមស្របសម្រាប់គណនី standard |
| `SpreadAvgMult` | `1.8` | រំលង entry បើ spread ធំជាងមធ្យម × 1.8 |
| `RiskPercent` | `0.5` | ហានិភ័យ 0.5% នៃ equity ក្នុងមួយ trade |
| `MaxOpenPositions` | `1` | បើកបានតែ 1 position |
| `MagicNumber` | `99887766` | លេខសម្គាល់ EA |
| `SlippagePoints` | `10` | Slippage អតិបរមាជា points |

ឯកសារនេះប្រើ៖

```mql5
#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
```

### កំហុស ៤ ដែលបានជួសជុលពី v5.00

1. **Indicator buffer មិនត្រូវបានកំណត់ជា series។**  
   v5.00 ចម្លងតម្លៃ ATR, RSI, MACD និង Bollinger ដោយមិនហៅ `ArraySetAsSeries(..., true)`។ ដូច្នេះ index `0` ជា bar ចាស់ ហើយសញ្ញា និង trailing ប្រើទិន្នន័យហួសសម័យ។  
   v5.01 កំណត់ series លើ `buf_atr_m1`, `buf_rsi_m1`, `buf_macd_main`, `buf_macd_sig`, `buf_bb_upper` និង `buf_bb_lower`។

2. **`ManagePositions()` ដំណើរការមុនពេល refresh indicator។**  
   v5.00 អាច trail, break-even ឬបិទ trade ដោយប្រើ buffer ទទេ ឬចាស់។  
   v5.01 ហៅ `RefreshIndicators()` នៅដើម `OnTick()` មុន `ManagePositions()`។

3. **Trailing stop ជ្រើស position ខុស។**  
   v5.00 ហៅ `PositionSelect(ticket)`។ ក្នុង MQL5 `PositionSelect()` ត្រូវការ **ឈ្មោះ symbol** មិនមែន ticket ទេ ដូច្នេះ trailing ច្រើនតែបរាជ័យ។  
   v5.01 ប្រើ `PositionSelectByTicket(ticket)` ក្នុង `ApplyTrailingStop()`។

4. **ការគណនា pinbar លើ M1 អាចចែកនឹងសូន្យ។**  
   បើ candle មាន `high == low` នោះ `range1` ស្មើ `0` ហើយសមាមាត្រ wick/body អាចខូច ឬឱ្យសញ្ញាមិនត្រឹមត្រូវ។  
   v5.01 គណនា pinbar តែពេល `range1 > 0`។

### របៀបដំឡើង និង compile ក្នុង MetaTrader 5

1. បើក MetaTrader 5។
2. ក្នុង menu ជ្រើស **File → Open Data Folder**។
3. បើក `MQL5` → `Experts`។
4. ចម្លង `ScalperPro_v5_Fixed.mq5` ទៅក្នុង folder `MQL5/Experts`។
5. ក្នុង MetaTrader 5 បើក **MetaEditor** (F4) ឬក្នុង Navigator ចុចស្តាំ **Expert Advisors → Refresh**។
6. បើក `ScalperPro_v5_Fixed.mq5` ក្នុង MetaEditor រួចចុច **Compile** (F7)។
7. ពិនិត្យថា tab Errors បង្ហាញ `0 errors`។ MetaEditor នឹងបង្កើត `ScalperPro_v5_Fixed.ex5` ក្នុង folder ដដែល។
8. ត្រឡប់ទៅ MetaTrader 5។ ក្នុង Navigator ចុចស្តាំ **Expert Advisors** រួចជ្រើស **Refresh**។
9. បើក chart **M1** នៃ symbol ដែលអ្នកចង់សាកល្បង។
10. អូស **ScalperPro_v5_Fixed** ដាក់លើ chart។
11. ក្នុងការកំណត់ EA ទុក **Allow Algo Trading** ឱ្យបើក រួចចុច **OK**។

### សាកល្បងលើ Demo មុន

ប្រើ **គណនី demo** មុនគណនី live។

1. Login ចូលគណនី demo ក្នុង MetaTrader 5។
2. ភ្ជាប់ EA ទៅ chart M1។
3. មើល tab Experts និង Journal សម្រាប់សារ compile, spread និង order។
4. អាចបើក **View → Strategy Tester** ជ្រើស `ScalperPro_v5_Fixed` ជ្រើស symbol និង M1 រួចសាកលើទិន្នន័យប្រវត្តិ។
5. ពិនិត្យថា spread, lot, break-even, trailing និង kill switch 15% ដំណើរការត្រឹមត្រូវ។
6. ទៅគណនី live តែបន្ទាប់ពីលទ្ធផល demo អាចទទួលយកបាន។ Spread, slippage និង fill លើ live អាចខុសពី demo។

### បើក Algo Trading

EA មិនអាចផ្ញើ order បានទេ រហូតដល់ algorithmic trading ត្រូវបានអនុញ្ញាត៖

1. ចុចប៊ូតុង **Algo Trading** លើ toolbar របស់ MetaTrader 5 ឱ្យបៃតង/បើក។
2. បើក **Tools → Options → Expert Advisors**។
3. បើក **Allow algorithmic trading**។
4. លើ chart ពិនិត្យថា icon EA បង្ហាញស្ថានភាពបើក។
5. បើ icon បិទ សូមបើក properties របស់ EA រួចបើក **Allow Algo Trading**។

បើ Algo Trading បិទ EA នៅតែអានតម្លៃ និង indicator បាន ប៉ុន្តែវានឹងមិនបើក ឬគ្រប់គ្រង trade ទេ។

### ចំណាំហានិភ័យ

Scalping អាស្រ័យលើ spread, commission, slippage និងការបំពេញ order របស់ broker។ លទ្ធផល demo ឬ Strategy Tester មិនធានាប្រាក់ចំណេញនាពេលអនាគតទេ។ ប្រើហានិភ័យលំនាំដើម 0.5% រក្សា `MaxOpenPositions = 1` ហើយបញ្ឈប់ EA បើ kill switch 15% ដំណើរការ។
