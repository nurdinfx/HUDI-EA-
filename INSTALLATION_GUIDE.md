# Hudi Gold Scalper EA — Installation Guide
**Version:** 1.0.0 | **Platform:** MetaTrader 5 | **Symbol:** XAUUSD

---

## Prerequisites

| Requirement | Details |
|-------------|---------|
| MetaTrader 5 | Build 3600 or later |
| Broker account | Demo account recommended for initial testing |
| Account type | Hedging or Netting (both supported) |
| Symbol | XAUUSD (or broker equivalent: GOLD, XAUUSDm, etc.) |
| Minimum balance | $10 (adjust risk settings accordingly) |

---

## Step 1 — Copy the Source File

1. Open MetaTrader 5.
2. Click **File → Open Data Folder**.
3. Navigate to: `MQL5 → Experts`
4. Copy `HudiGoldScalper.mq5` into this folder.

---

## Step 2 — Compile the EA

1. In MT5, open **MetaEditor** (`F4` or Tools → MetaEditor).
2. In the Navigator panel, expand **Experts** and double-click `HudiGoldScalper`.
3. Press **F7** (or Build → Compile).
4. Verify: **0 errors, 0 critical warnings** in the Errors tab.
5. The compiled `HudiGoldScalper.ex5` appears automatically in the same folder.

---

## Step 3 — Attach to Chart

1. In MT5, open an **XAUUSD** chart.
2. Set the chart timeframe to **M5**.
3. In the Navigator panel, expand **Expert Advisors**.
4. Drag-and-drop `HudiGoldScalper` onto the chart, **or** double-click it.
5. In the EA settings dialog:
   - Tab **Common**: Enable **Allow automated trading** ✓
   - Tab **Inputs**: Review and configure parameters (see Section 6 below).
6. Click **OK**.

---

## Step 4 — Enable Auto-Trading

- Click the **AutoTrading** button in the MT5 toolbar (must be **green**).
- The smiley face in the top-right corner of the chart turns **green** when the EA is active.

---

## Step 5 — Verify Operation

After attaching, check:
- Dashboard appears in the top-left corner of the chart.
- Journal tab shows: `[HudiGS] EA initialised successfully.`
- STATUS field on dashboard shows: **ACTIVE**

---

## Step 6 — Input Parameter Reference

### General Settings
| Parameter | Default | Description |
|-----------|---------|-------------|
| MagicNumber | 20240101 | Unique ID; change if running multiple EAs |
| EA_Comment | HudiGS | Prefix for order comments |
| EnableLiveTrading | false | Must be `true` for live accounts |
| VerboseLogging | true | Detailed journal output |

### Strategy Settings
| Parameter | Default | Description |
|-----------|---------|-------------|
| EntryTimeframe | M5 | Timeframe for entry signals |
| TrendTimeframe | M15 | Timeframe for trend filter |
| EMA_Fast | 9 | Fast EMA period |
| EMA_Slow | 21 | Slow EMA period |
| RSI_Period | 14 | RSI period |
| RSI_OB | 70 | Overbought level (avoid buys above) |
| RSI_OS | 30 | Oversold level (avoid sells below) |
| ATR_Period | 14 | ATR period for SL/TP/grid spacing |

### Lot Sizing
| Parameter | Default | Description |
|-----------|---------|-------------|
| UseFixedLot | false | Switch to fixed lot mode |
| FixedLot | 0.01 | Fixed lot (if UseFixedLot = true) |
| RiskPerBasketPct | 0.5 | % of equity at risk per basket |

### TP / SL
| Parameter | Default | Description |
|-----------|---------|-------------|
| ATR_SL_Multiplier | 1.5 | SL = ATR × multiplier |
| ATR_TP_Multiplier | 2.5 | TP = ATR × multiplier |
| BasketTP_USD | 3.0 | Close all when basket profit ≥ $3 |
| BasketSL_USD | -2.0 | Close all when basket loss ≤ -$2 |

### Grid Settings (disabled by default)
| Parameter | Default | Description |
|-----------|---------|-------------|
| EnableGrid | false | Enable grid trading |
| MaxGridPositions | 2 | Max positions in basket |
| GridATR_Multiplier | 1.0 | Spacing = ATR × multiplier |
| UseFixedGridLot | true | All grid levels use same lot |
| GridLotMultiplier | 1.0 | Lot multiplier (1.0 = no martingale) |

### Risk Management
| Parameter | Default | Description |
|-----------|---------|-------------|
| DailyLossLimitPct | 2.0 | Halt trading if daily loss > 2% |
| MaxDrawdownPct | 5.0 | Halt trading if DD > 5% |
| MaxInitialPositions | 1 | Max positions without grid |
| MaxSpreadPoints | 50 | Reject entry if spread > 50 pts |
| MaxSlippage | 30 | Max slippage in points |
| MinFreeMarginPct | 20.0 | Reject if free margin < 20% equity |

### Equity Protection
| Parameter | Default | Description |
|-----------|---------|-------------|
| EquityStopPct | 90.0 | Emergency close if equity < 90% balance |

---

## Step 7 — Strategy Tester Setup

1. Open **View → Strategy Tester** (`Ctrl+R`).
2. Settings:
   - Expert Advisor: `HudiGoldScalper`
   - Symbol: `XAUUSD`
   - Timeframe: `M5`
   - Model: **Every tick based on real ticks** (best quality)
   - Spread: Use current (or set fixed 20–30 pts for XAUUSD)
   - Dates: Minimum 3 months of data
3. Click **Start**.
4. Review: **Drawdown**, **Profit Factor**, **Win Rate**, trade list.

---

## Troubleshooting

| Issue | Solution |
|-------|---------|
| Smiley face is grey | Enable AutoTrading in toolbar |
| "0 errors but no trades" | Check journal; may be waiting for valid signal |
| "Live account detected, EA disabled" | Set `EnableLiveTrading = true` (only after demo testing) |
| "Spread too high" | Increase `MaxSpreadPoints` or wait for lower spread |
| "SL distance < broker stop level" | Increase `ATR_SL_Multiplier` |
| Dashboard not visible | Ensure `ShowDashboard = true` and chart zoom |

---

## Important Warnings

> ⚠ **DEMO TESTING REQUIRED** — Run on a demo account for minimum 4–8 weeks before any live deployment.
>
> ⚠ **NO GUARANTEED PROFITS** — This EA does not guarantee returns. Capital can be lost.
>
> ⚠ **GRID IS OFF BY DEFAULT** — Enable only after understanding the risks and testing thoroughly.
