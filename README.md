<img src="assets/icon.svg" width="64" height="64" alt="">

# Popit for MetaTrader 5

A read-only utility indicator showing estimated profit/loss if open positions
close at their configured TP or SL. The box stays at the chart's bottom left on
every timeframe. It refreshes every second by default, even without chart ticks.
It never places orders or changes stops.

[![Download Popit for MT5](https://img.shields.io/badge/Download_Popit_for_MT5-2563EB?style=for-the-badge&logo=windows&logoColor=white)](https://github.com/nrmnqdds/popit/releases/latest/download/Popit.ex5)

## Screenshot

> <img width="1742" height="732" alt="sig s + bearish engulfing" src="https://github.com/user-attachments/assets/b58b4304-dffa-4ef6-8654-b8024101559d" />
> Opened indicator

> <img width="1742" height="732" alt="sig s + bearish engulfing collapsed popit" src="https://github.com/user-attachments/assets/2a35cf39-f4f5-4dad-b4d1-dcae6d6eb59d" />
> Collapsed indicator

## Install

1. In MT5, choose **File > Open Data Folder**.
2. Copy `Popit.ex5` into `MQL5/Indicators/Popit/` (create the folder).
3. Refresh **Navigator > Indicators**, then attach **Popit** to a chart.
4. Leave its MT5 **Visualization** setting enabled for all timeframes.

Only `.ex5` is needed to run it. To edit/recompile in MetaEditor, put
`Popit.mq5` and `PopitCore.mqh` together in that same folder.
AutoTrading and DLL imports are not required. Existing EAs can stay on the chart.

Click **-** in the top-right corner of the panel to hide it. A small **POPIT**
button remains at the bottom left; click it to reopen the panel with fresh values.
Each indicator instance has its own toggle. Removing the indicator removes its
button too. Changing the chart timeframe or symbol preserves the collapsed state.
Changing indicator inputs or removing and reattaching it opens the panel again.
The indicator list labels instances `POPIT #1`, `POPIT #2`, etc. so each can be
removed individually.

## Panel values

| Row | Meaning |
| --- | --- |
| At TP | Sum of entry-to-TP gross P/L for positions with a TP. |
| At SL | Sum of entry-to-SL gross P/L for positions with an SL. Negative means loss; positive means profit locked by stops beyond entry. |
| Reward / balance | `max(TP total, 0) / current account balance * 100`. |
| Risk / balance | `max(-SL total, 0) / current account balance * 100`. |
| Risk : reward | `1 : (paired TP P/L / -paired SL P/L)`, using only positions with **both** TP and SL. |

TP and SL are counted independently: a position with just a TP contributes only
to the TP total; one with just an SL contributes only to the SL total. Positions
with neither contribute to neither total. Missing levels are never treated as
zero risk. TP, SL, and paired-position counts are hidden from the panel.

The ratio shows `N/A` with no paired positions, missing paired data, nonpositive
paired reward, or no net paired loss. Percentages show `N/A` for a zero/negative
balance or absent levels. Missing quotes/specifications or an unsupported
instrument mode make the affected total and percentage `N/A`; no partial total
is presented as a complete estimate.

Amounts use `ACCOUNT_CURRENCY` and its reported decimal precision.
Values measure the current position from its entry, rather than the additional
change from its floating P/L. Partial closes use the remaining volume and MT5's
reported entry price. Netting accounts show the net position; hedging accounts
count every open ticket separately.

## Inputs

- **InpScope:** all account positions (default), or current chart symbol only.
- **InpFilterMagic / InpMagicNumber:** optional magic-number filter; zero selects manual positions when the filter is enabled.
- **InpLeft / InpBottom:** offsets in pixels. Panel size: 340 x 224 pixels (252 high when an offline/data warning is shown). Collapsed button: 84 x 28 pixels.
- **InpRefreshSeconds:** 1–60 seconds, default 1.
- **Colors:** background, text, profit, and loss colors.

The indicator reads **open positions**, excluding pending orders and history.
Attach it separately to each chart where you want the box. Timeframe changes
rebuild the panel; removal deletes only its own objects. Multiple instances have
separate object names; set different offsets to avoid overlap.

## Calculation scope and limits

These are scenario estimates, not guaranteed settlement amounts. TP and SL are
separate hypothetical outcomes and may not all be reachable together on a hedged
portfolio. Positions without SL can lose money beyond the displayed risk.
Commission, swap, slippage, gaps, and future currency-rate changes are excluded.

MT5 prohibits `OrderCalcProfit` in indicators. Popit uses the documented
contract-size P/L formula for Forex, CFDs (including indices), and stocks. Signed
P/L is converted from the instrument's profit currency using available bid/ask FX
quotes, directly or via a common bridge currency. Currency metadata handles
broker symbol prefixes/suffixes. Required conversion symbols may be added to
Market Watch; quotes load asynchronously and are retried on the next refresh.
Broker-specific account units such as cent currencies require a quoted conversion
route; Popit does not guess their multiplier.

Futures use the broker's account-currency profit/loss tick values and tick size
without a second conversion. Exchange futures and FORTS are supported, excluding
exchange-specific adjustments beyond price P/L. Bonds, collateral, and unknown
modes show unavailable data. Broker specifications must be correct. Offline
conversion uses the last available quotes and shows an offline status. Last
quotes may be stale, including while markets are closed.

References: [MQL5 program restrictions](https://www.mql5.com/en/docs/runtime/running),
[symbol calculation modes](https://www.mql5.com/en/docs/constants/environment_state/marketinfoconstants),
[deposit-currency tick values](https://www.mql5.com/en/articles/3270).

## Build and verify

```powershell
.\scripts\Build.ps1
.\scripts\Test-Core.ps1
.\scripts\Test-Panel.ps1
```

The build uses your JustMarkets MetaEditor by default; pass `-MetaEditorPath` for
another installation. It removes stale build outputs, requires zero compiler
errors/warnings, and verifies a newly generated `.ex5`. Core tests use Visual
Studio C++ to compile the same portable `PopitCore.mqh` used by the indicator.
They cover price P/L, signed conversion, invalid data, and ratio edge cases;
they do not exercise broker access or chart rendering.

Panel regression tests launch a fresh portable MT5 copy under ignored
`artifacts/panel-runtime-*`, without account credentials or live trading. They
exercise the production panel code, native chart events, real timeframe changes,
multiple instances, removal, and preservation of unrelated drawings. The test
adapter sends a custom event into the production click handler. No live terminal
profiles or installed indicators are changed. Pass `-MetaTraderRoot` to use
another MT5 installation containing the stock `Bases/Default` and `Profiles`.

Validate in a demo MT5 account before relying on it:

1. Check the empty panel with no positions.
2. Open a buy and a sell. Set TP only, SL only, both, and neither; check the corresponding totals.
3. Compare amounts to MT5's own TP/SL money estimates, accounting for excluded costs and current FX rates.
4. Move SL past entry and check positive P/L; also test break-even stops.
5. Modify stops, partially close, change scope/magic filters, and switch timeframes.
6. Check another account currency and a cross-currency symbol; test hedging/netting where available.
7. Resize the chart, attach another instance at different offsets, then remove both and check cleanup.
8. Hide the panel, wait through several refresh intervals, and change timeframes several times. Check that only its POPIT button remains visible, then reopen it and check that values update immediately. Repeat with two instances at different offsets, leaving one collapsed and the other expanded; each should retain its own state. Remove and reattach an instance and check that it opens normally.

The `compile-mql5` and `paint-objects` skills from the neighboring `candlestix`
project guided compilation, stable object names, updates, and redraws.

## Releases

Release-please maintains version and changelog updates. Merging its release PR
builds the indicator on a dedicated Windows runner and publishes the verified
EX5, SHA-256 checksum, and build metadata. Compiled files are excluded from Git.
See [the release guide](docs/RELEASING.md) and [changelog](CHANGELOG.md).
