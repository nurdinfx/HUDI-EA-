# Hudi Gold Scalper EA — Technical Audit Report (v1.2)
**Version:** 1.2.0  
**Date:** 2026-11-27

---

## 1. Compilation Results (Actual MetaEditor64 Output)

- **Compiler:** `C:\Program Files\MetaTrader 5\MetaEditor64.exe`
- **Source:** `HudiGoldScalper.mq5` (v1.2.0)
- **Result:** **`0 errors, 0 warnings, 1846 ms elapsed, cpu='X64 Regular'`**
- **Binary:** [HudiGoldScalper.ex5](file:///c:/Users/nuurd/Documents/HUDI%20GOLD%20SCALPER%20EA/HudiGoldScalper.ex5) (also copied to MT5 `MQL5\Experts\HudiGoldScalper.ex5`)
- **Full Log:** [COMPILE_LOG_v1.2.txt](file:///c:/Users/nuurd/Documents/HUDI%20GOLD%20SCALPER%20EA/COMPILE_LOG_v1.2.txt)

---

## 2. v1.2 Revisions Implemented & Verified in Code

| Requirement | Implementation | Verified in Code |
|-------------|----------------|------------------|
| 1. Minimum Lot Risk Protection | `CalcLot()` uses `OrderCalcProfit()`, rejects if `SYMBOL_VOLUME_MIN` > remaining risk budget, never rounds up to `minLot`, never falls back to `FixedLot` | ✅ Yes |
| 2. Basket-Level Risk Management | `CalculateExistingBasketRiskUSD()` + `GetRemainingBasketRiskUSD()` deduct existing SL risk from `RiskPerBasketPct`; `GridLotMultiplier` constrained `<= 1.0` | ✅ Yes |
| 3. Global Grid Position Limit | `MaxGridPositions` enforces `CountAllBasketPositions()` (BUY + SELL combined, including initial trade); `RunScalpingEngine()` re-counts between BUY & SELL | ✅ Yes |
| 4. Reliable Trade History Accounting | `OnTradeTransaction()` processes `TRADE_TRANSACTION_DEAL_ADD` closing deals with `PROFIT + COMMISSION + SWAP + FEE` and `gProcessedDeals[]` deduplication | ✅ Yes |
| 5. Separate Drawdown Protection | `DailyLossBreached()` (`gDayStartBalance`), `DailyDrawdownBreached()` (`gDayPeakEquity`), `AccountDrawdownBreached()` (`gAccountPeakEquity`), `CheckEquityProtection()` (`ACCOUNT_BALANCE`) | ✅ Yes |
| 6. Emergency Stop Reliability | `ClosePositionReliable()` verifies `TRADE_RETCODE_DONE` + `!PosInfo.SelectByTicket(ticket)` with `CloseRetryCount` retries; `gEmergencyStop` persisted across restarts | ✅ Yes |

---

## 3. Testing Status (Honest Reporting)

> [!IMPORTANT]
> Compilation succeeded (`0 errors, 0 warnings`), and all logic was verified by static code inspection. **Runtime execution tests in MT5 Strategy Tester and Demo forward testing have NOT been executed yet.**

### Required Test Matrix (To Execute in MT5 Strategy Tester & Demo)

| # | Test Scenario | Expected Outcome | Status |
|---|---------------|------------------|--------|
| 1 | \$10 account, `UseFixedLot=false`, `RiskPerBasketPct=0.5` | EA refuses trade and logs `RISK REJECTION: min lot 0.01 SL loss ... exceeds remaining basket risk budget` | ⏳ Pending MT5 run |
| 2 | Minimum lot incompatibility | `CalcLot()` returns `0.0` with no silent `FixedLot` fallback | ⏳ Pending MT5 run |
| 3 | Simultaneous BUY/SELL signals | `CountAllBasketPositions()` re-checked before SELL; total never exceeds `MaxGridPositions` | ⏳ Pending MT5 run |
| 4 | Maximum grid position enforcement | `RunBuyGrid()` / `RunSellGrid()` stop at `MaxGridPositions` (global) and `MaxPositionsPerDirection` | ⏳ Pending MT5 run |
| 5 | Broker-side SL/TP accounting | `OnTradeTransaction()` updates `gDailyRealizedPL`, `gTotalTrades`, `gWinTrades`/`gLossTrades` including commission/swap/fee | ⏳ Pending MT5 run |
| 6 | Terminal restart persistence | `HudiGS_State.bin` restores `gDayStartBalance`, `gDayPeakEquity`, `gAccountPeakEquity`, `gDailyRealizedPL`, and `gEmergencyStop` | ⏳ Pending MT5 run |
| 7 | Failed close requests | `ClosePositionReliable()` retries up to `CloseRetryCount` and does not treat `TRADE_RETCODE_PLACED` as closed | ⏳ Pending MT5 run |
| 8 | Spread spikes & insufficient margin | `SpreadOK()` and `FreeMarginOK()` reject entry and log reason | ⏳ Pending MT5 run |

---

## 4. Deliverables

- [HudiGoldScalper.mq5](file:///c:/Users/nuurd/Documents/HUDI%20GOLD%20SCALPER%20EA/HudiGoldScalper.mq5)
- [HudiGoldScalper.ex5](file:///c:/Users/nuurd/Documents/HUDI%20GOLD%20SCALPER%20EA/HudiGoldScalper.ex5)
- [COMPILE_LOG_v1.2.txt](file:///c:/Users/nuurd/Documents/HUDI%20GOLD%20SCALPER%20EA/COMPILE_LOG_v1.2.txt)
- [AUDIT_REPORT.md](file:///c:/Users/nuurd/Documents/HUDI%20GOLD%20SCALPER%20EA/AUDIT_REPORT.md)
- [RISK_MANAGEMENT_DOCUMENTATION.md](file:///c:/Users/nuurd/Documents/HUDI%20GOLD%20SCALPER%20EA/RISK_MANAGEMENT_DOCUMENTATION.md)
- [CONFIGURATION_PRESETS.md](file:///c:/Users/nuurd/Documents/HUDI%20GOLD%20SCALPER%20EA/CONFIGURATION_PRESETS.md)
- [CHANGELOG_v1.2.md](file:///c:/Users/nuurd/Documents/HUDI%20GOLD%20SCALPER%20EA/CHANGELOG_v1.2.md)
