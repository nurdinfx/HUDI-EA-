# Hudi Gold Scalper EA — Risk Management Documentation (v1.2)
**Version:** 1.2.0 | **Author:** Hudi-Soft

---

## Overview

Version 1.2 implements strict capital-preservation controls. If a small account (such as \$10) cannot safely trade XAUUSD within the configured risk budget at the broker's minimum volume (`SYMBOL_VOLUME_MIN`), the EA refuses the trade rather than violating risk limits.

```
Layer 1: Pre-trade validation (spread, margin, broker stop-level, minimum lot risk budget)
Layer 2: Basket-level risk budget (remaining risk = equity * RiskPerBasketPct% - existing SL risk)
Layer 3: Per-position Stop Loss & Take Profit (ATR-based)
Layer 4: Basket-level TP/SL (USD target / USD floor)
Layer 5: Daily Loss Limit (reference: gDayStartBalance)
Layer 6: Daily Drawdown Limit (reference: gDayPeakEquity)
Layer 7: Maximum Account Drawdown Limit (reference: gAccountPeakEquity)
Layer 8: Emergency Equity Protection (reference: ACCOUNT_BALANCE, hard close + persistent lock)
Layer 9: Global Grid Position Cap (BUY + SELL combined <= MaxGridPositions)
Layer 10: Reliable Deal History Accounting (OnTradeTransaction) & State Persistence
```

---

## 1. Minimum Lot & Basket-Level Risk Sizing (`UseFixedLot = false`)

1. **Total Basket Budget:**
   `totalBudget = Equity * (RiskPerBasketPct / 100.0)`
2. **Existing Basket Risk:**
   For every open position matching `_Symbol` and `MagicNumber`, `CalculateExistingBasketRiskUSD()` computes the exact SL loss using `OrderCalcProfit()` from `PriceOpen()` to `StopLoss()`. If any open position lacks a Stop Loss (`StopLoss() <= 0`), new entries are blocked.
3. **Remaining Budget:**
   `remainingRiskUSD = MathMax(0.0, totalBudget - existingRisk)`
4. **Minimum Lot Gate:**
   The EA calls `OrderCalcProfit()` for `SYMBOL_VOLUME_MIN`. If the expected SL loss at `SYMBOL_VOLUME_MIN` exceeds `remainingRiskUSD`, the trade is **rejected** and logged. The EA never rounds up to `SYMBOL_VOLUME_MIN` and never falls back to `FixedLot`.
5. **Step-Floored Lot Sizing:**
   Lots are floored down (`MathFloor`) to `SYMBOL_VOLUME_STEP` and verified again with `OrderCalcProfit()`.

### \$10 Account Example
- Equity = \$10.00, `RiskPerBasketPct = 0.5%` → `totalBudget = $0.05`.
- On XAUUSD, `0.01` lot with a \$2.25 SL distance has an expected SL loss of ~\$2.25.
- Because `\$2.25 > \$0.05`, the EA **refuses the trade** and logs:
  `RISK REJECTION: min lot 0.01 SL loss ($2.2500) exceeds remaining basket risk budget ($0.0500).`

---

## 2. Global Grid Position Limits & Anti-Martingale

- `MaxGridPositions` caps the **total** number of open positions (`BUY + SELL` combined, including the initial scalping position).
- `MaxPositionsPerDirection` optionally caps positions in a single direction.
- `GridLotMultiplier` is validated in `OnInit()` to be `> 0.0` and `<= 1.0`. Any configuration `> 1.0` fails initialization (`INIT_PARAMETERS_INCORRECT`).

---

## 3. Four Separate Drawdown & Loss Controls

| Control | Parameter | Reference | Trigger Condition | Action |
|---------|-----------|-----------|-------------------|--------|
| **Daily Loss Limit** | `DailyLossLimitPct` (2.0%) | `gDayStartBalance` | `gDailyRealizedPL + floatPL <= -(gDayStartBalance * DailyLossLimitPct%)` | Halts new entries for the day |
| **Daily Drawdown** | `DailyDrawdownPct` (3.0%) | `gDayPeakEquity` (intraday peak) | `(gDayPeakEquity - equity) / gDayPeakEquity * 100 >= DailyDrawdownPct` | Halts new entries for the day |
| **Max Account Drawdown** | `MaxDrawdownPct` (5.0%) | `gAccountPeakEquity` (persisted peak) | `(gAccountPeakEquity - equity) / gAccountPeakEquity * 100 >= MaxDrawdownPct` | Halts new entries |
| **Emergency Equity Stop** | `EquityStopPct` (90.0%) | `ACCOUNT_BALANCE` | `equity < balance * (EquityStopPct / 100)` with open positions | Closes all positions + persistent `gEmergencyStop = true` |

---

## 4. Reliable Deal Accounting & Emergency Closure

- **`OnTradeTransaction()`** tracks `TRADE_TRANSACTION_DEAL_ADD` events for closing deals (`DEAL_ENTRY_OUT`, `DEAL_ENTRY_INOUT`, `DEAL_ENTRY_OUT_BY`), summing `DEAL_PROFIT + DEAL_COMMISSION + DEAL_SWAP + DEAL_FEE` and deduplicating via `gProcessedDeals[]`.
- **`ClosePositionReliable()`** retries failed closes up to `CloseRetryCount` times, requiring `TRADE_RETCODE_DONE` **and** confirmation that `PosInfo.SelectByTicket(ticket)` is `false`. `TRADE_RETCODE_PLACED` alone is never treated as closed.
- **`gEmergencyStop`** is persisted in `HudiGS_State.bin` so terminal restarts do not clear an active emergency lockout.
