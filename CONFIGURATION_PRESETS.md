# Hudi Gold Scalper EA — Configuration Presets (v1.2)
**Version:** 1.2.0

> [!IMPORTANT]
> In v1.2, when `UseFixedLot = false`, the EA strictly enforces `RiskPerBasketPct`. On a **\$10 account** trading XAUUSD at `0.01` minimum lot, a `0.5%` risk budget (\$0.05) is smaller than the broker's minimum-lot SL loss, so risk-based mode will **refuse trades** to protect capital. Use **Preset 1** (`UseFixedLot = true` for explicit micro-lot demo observation) or **Preset 2** (risk-based refusal test on \$10).

---

## PRESET 1 — \$10 Demo Micro-Lot Observation (Fixed 0.01 Lot, No Grid)

**Use case:** Observing EA signal execution on a \$10 demo account where fixed `0.01` lot is explicitly accepted by the user.

```
MagicNumber              = 20240101
EnableLiveTrading        = false
UseFixedLot              = true
FixedLot                 = 0.01
RiskPerBasketPct         = 0.5
ATR_SL_Multiplier        = 1.5
ATR_TP_Multiplier        = 2.5
BasketTP_USD             = 1.50
BasketSL_USD             = -1.00
EnableGrid               = false
MaxGridPositions         = 1
MaxPositionsPerDirection = 1
DailyLossLimitPct        = 2.0
DailyDrawdownPct         = 3.0
MaxDrawdownPct           = 5.0
MaxSpreadPoints          = 45
EquityStopPct            = 90.0
CloseRetryCount          = 3
```

---

## PRESET 2 — \$10 Risk-Gate Verification (Risk-Based, Expects Trade Refusal)

**Use case:** Verifying v1.2 Minimum Lot Risk Protection on a \$10 demo account. With `UseFixedLot = false` and `RiskPerBasketPct = 0.5`, the EA must refuse XAUUSD `0.01` trades and log `RISK REJECTION`.

```
MagicNumber              = 20240102
EnableLiveTrading        = false
UseFixedLot              = false
RiskPerBasketPct         = 0.5
ATR_SL_Multiplier        = 1.5
ATR_TP_Multiplier        = 2.5
BasketTP_USD             = 1.50
BasketSL_USD             = -1.00
EnableGrid               = false
MaxGridPositions         = 2
MaxPositionsPerDirection = 2
DailyLossLimitPct        = 2.0
DailyDrawdownPct         = 3.0
MaxDrawdownPct           = 5.0
MaxSpreadPoints          = 50
EquityStopPct            = 90.0
```

---

## PRESET 3 — Funded Demo (\$500–\$2,000, Scalping + Controlled Grid)

**Use case:** Demo forward testing with basket-level risk budgeting and global 2-position grid cap.

```
MagicNumber              = 20240103
EnableLiveTrading        = false
UseFixedLot              = false
RiskPerBasketPct         = 1.0
ATR_SL_Multiplier        = 1.5
ATR_TP_Multiplier        = 2.5
BasketTP_USD             = 10.00
BasketSL_USD             = -6.00
EnableGrid               = true
MaxGridPositions         = 2
MaxPositionsPerDirection = 2
GridATR_Multiplier       = 1.0
UseFixedGridLot          = true
GridLotMultiplier        = 1.0
DailyLossLimitPct        = 2.0
DailyDrawdownPct         = 3.0
MaxDrawdownPct           = 5.0
MaxSpreadPoints          = 50
EquityStopPct            = 92.0
CloseRetryCount          = 3
```
