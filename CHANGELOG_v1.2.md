# Hudi Gold Scalper EA — Changelog v1.2

**Release Date:** 2026-11-27  
**Previous Version:** 1.1.0  
**Current Version:** 1.2.0

---

## Summary of Critical Risk Engine Revisions

### 1. Minimum Lot Risk Protection
- `CalcLot()` now computes exact Stop Loss risk in account currency using `OrderCalcProfit()`.
- Removed automatic clamping up to `SYMBOL_VOLUME_MIN` in risk-based mode (`UseFixedLot = false`).
- Removed silent fallback to `FixedLot` when risk calculations fail or symbol specs are invalid.
- If `SYMBOL_VOLUME_MIN` SL loss exceeds the remaining basket risk budget (e.g., on a \$10 account with 0.5% risk = \$0.05), `CalcLot()` returns `0.0`, rejects the trade, and logs the exact dollar amounts.

### 2. Basket-Level Risk Management
- `RiskPerBasketPct` now governs the **total permitted risk across the entire basket**, not per-position risk.
- Added `CalculateExistingBasketRiskUSD()` and `GetRemainingBasketRiskUSD()` to sum the SL risk of all open positions on `_Symbol` + `MagicNumber` before opening any new initial or grid trade.
- If any existing position has no SL (`StopLoss() <= 0`), new entries are blocked.
- `GridLotMultiplier` is strictly constrained to `0 < GridLotMultiplier <= 1.0` in `OnInit()` (`INIT_PARAMETERS_INCORRECT` otherwise) and clamped with `MathMin(GridLotMultiplier, 1.0)` at runtime.

### 3. Global Grid Position Limit
- `MaxGridPositions` now enforces the **global position cap** (`CountAllBasketPositions()`, counting BUY + SELL together, including the initial trade).
- Added `MaxPositionsPerDirection` (default `2`) as an optional per-direction cap.
- `RunScalpingEngine()` re-counts `CountAllBasketPositions()` between BUY and SELL checks so simultaneous BUY/SELL signals cannot exceed `MaxGridPositions`.

### 4. Reliable Trade History Accounting
- Implemented `OnTradeTransaction()` to listen for `TRADE_TRANSACTION_DEAL_ADD`.
- Filters closing deals (`DEAL_ENTRY_OUT`, `DEAL_ENTRY_INOUT`, `DEAL_ENTRY_OUT_BY`) by `_Symbol`, `MagicNumber`, and trading day.
- Accounts for `DEAL_PROFIT + DEAL_COMMISSION + DEAL_SWAP + DEAL_FEE`.
- Added `IsDealProcessed()` / `MarkDealProcessed()` deduplication ring buffer (`gProcessedDeals[]`).
- Removed manual P&L counting from `CloseAllPositions()` so broker SL, broker TP, basket TP/SL, and emergency closes all update statistics through one single source of truth.

### 5. Separate Drawdown & Loss Controls
- **Daily Loss Limit (`DailyLossLimitPct`):** Reference = `gDayStartBalance` (realized + floating daily P&L).
- **Daily Drawdown (`DailyDrawdownPct`):** Reference = `gDayPeakEquity` (intraday high-water mark equity, reset daily).
- **Maximum Account Drawdown (`MaxDrawdownPct`):** Reference = `gAccountPeakEquity` (persisted peak-to-trough equity).
- **Emergency Equity Protection (`EquityStopPct`):** Reference = `ACCOUNT_BALANCE` (hard floor that closes all positions and locks trading).

### 6. Emergency Stop Reliability
- Added `ClosePositionReliable()` with `CloseRetryCount` (default `3`) and `CloseRetryDelayMs` (default `150` ms).
- Does **not** treat `TRADE_RETCODE_PLACED` as closure confirmation; requires `TRADE_RETCODE_DONE` AND verification that `PosInfo.SelectByTicket(ticket)` returns `false`.
- Persists `gEmergencyStop` in `DailyState` (`HudiGS_State.bin`) so emergency lockout survives terminal restarts until explicitly reset by the user.
