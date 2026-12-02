# Hudi Gold Scalper EA — Known Limitations & Bugs
**Version:** 1.0.0

---

## Known Limitations

### L1 — Netting Account Grid Behaviour
On **netting accounts**, opening a position in the same direction when one already exists will modify the existing position's volume, not add a new one. The grid engine may behave differently than expected. Test grid mode only on **hedging accounts**.

### L2 — Minimum Lot Constraint on Small Accounts
On accounts with balance under ~$50, risk-based sizing will almost always round to the broker's minimum lot (typically 0.01). This means the **effective risk per trade may exceed the configured `RiskPerBasketPct`** when the minimum lot is larger than the calculated ideal. The EA logs this but still places the trade at minimum lot — it does NOT place trades above minimum lot to meet risk targets.

**Workaround:** Use `UseFixedLot = true` with `FixedLot = 0.01` on micro accounts.

### L3 — Basket TP/SL is USD-Fixed
`BasketTP_USD` and `BasketSL_USD` are fixed USD values, not percentage-based. On larger accounts, these may be too tight. Adjust proportionally to account size.

### L4 — No Trailing Stop
The current version does not implement a trailing stop loss. Per-position TP/SL levels are fixed at order placement based on ATR. Future versions may add trailing.

### L5 — Single Symbol Only
The EA manages a basket only for the chart's symbol. It cannot cross-hedge between XAUUSD and other instruments.

### L6 — Strategy Tester Dashboard Limitation
The on-chart dashboard (OBJ_BUTTON, OBJ_LABEL) renders in Strategy Tester visual mode, but button click events (`CHARTEVENT_OBJECT_CLICK`) may not fire in the tester. The Emergency Stop button is a live-chart feature.

### L7 — Indicator Warm-Up Period
On EA startup or when first attached to a chart with limited history, indicators require a warm-up period (typically 50+ bars). The EA will log "Indicators not ready yet." and not trade during this period. This is correct behaviour.

### L8 — Server Time Dependency for Day Reset
The new-day detection uses `TimeCurrent()` (broker server time). If you trade across brokers with different server timezones, the daily P&L reset will occur at different wall-clock times.

### L9 — No News Filter
The EA does not connect to an economic calendar or news feed. Spread filter (`MaxSpreadPoints`) provides indirect protection during news events when spreads widen, but it does not block trading in the minutes before high-impact news.

### L10 — ORDER_FILLING_FOK Dependency
The EA uses `ORDER_FILLING_FOK` (Fill-or-Kill). Some brokers only support `ORDER_FILLING_IOC` or `ORDER_FILLING_RETURN`. If trades are rejected with retcode 10030, change the filling type in the `OpenBuy`/`OpenSell` functions to match your broker.

**How to identify your broker's filling mode:**
```mql5
ENUM_ORDER_TYPE_FILLING filling =
    (ENUM_ORDER_TYPE_FILLING)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
```

---

## Known Bugs

### B1 — None Identified at Release
No critical bugs were identified during code review. All logic paths have been reviewed for correctness. Extensive demo testing is required to surface edge cases.

---

## Planned Future Improvements

| Feature | Priority |
|---------|---------|
| Trailing Stop Loss | Medium |
| News filter (economic calendar API) | Low |
| Multi-timeframe signal strength weighting | Medium |
| Configurable order filling mode | High |
| Automated .set file export | Low |
| Email / push notification on Emergency Stop | Medium |
| Walk-forward optimisation parameter set | Low |

---

## Reporting Bugs

When reporting a bug, provide:
1. MT5 build number (Help → About)
2. Broker name and account type (hedging/netting)
3. Full journal log from the incident (copy from MT5 Journal tab)
4. EA input settings in use (.set file if available)
5. Screenshots of the trade list showing unexpected behaviour
