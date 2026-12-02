# Hudi Gold Scalper EA — Project Overview
**Owner:** Hudi-Soft | **Version:** 1.0.0 | **Platform:** MetaTrader 5

---

## Deliverables Checklist

| # | Deliverable | File | Status |
|---|-------------|------|--------|
| 1 | MQL5 source code | `HudiGoldScalper.mq5` | ✅ Ready |
| 2 | Compiled EA | `HudiGoldScalper.ex5` | ⏳ Compile in MetaEditor |
| 3 | Installation guide | `INSTALLATION_GUIDE.md` | ✅ Ready |
| 4 | Configuration presets | `CONFIGURATION_PRESETS.md` | ✅ Ready |
| 5 | Risk management documentation | `RISK_MANAGEMENT_DOCUMENTATION.md` | ✅ Ready |
| 6 | Known limitations & bugs | `KNOWN_LIMITATIONS.md` | ✅ Ready |
| 7 | Strategy Tester reports | Generate after compilation | ⏳ Demo phase |
| 8 | Demo testing report | Generate after 4–8 weeks | ⏳ Demo phase |

---

## Module Architecture

```
HudiGoldScalper.mq5
│
├── Section 1  ─ Input Parameters (all configurable)
├── Section 2  ─ Global State (indicators, daily PL, stats)
├── Section 3  ─ Utility Helpers (lot normalisation, bar detection)
├── Section 4  ─ Persistence (daily state save/load across restarts)
├── Section 5  ─ Indicator Access (EMA, RSI, ATR handles)
├── Section 6  ─ Market Analysis Engine (closed-bar signals)
├── Section 7  ─ Spread / Slippage Filter
├── Section 8  ─ Risk Management Engine (lot calc, margin, broker validation)
├── Section 9  ─ Basket Management (position counting, PL aggregation)
├── Section 10 ─ Basket TP / SL Check (USD-level targets)
├── Section 11 ─ Equity Protection (hard floor, emergency trigger)
├── Section 12 ─ Trade Execution Manager (CTrade, return-code validation)
├── Section 13 ─ Scalping Engine (first position, M5+M15 signal)
├── Section 14 ─ Grid Engine (ATR-spaced levels, no martingale)
├── Section 15 ─ Professional Dashboard (canvas overlay, emergency button)
├── Section 16 ─ Performance Statistics (journal print)
├── Section 17 ─ Live Account Guard
├── Section 18 ─ Account Mode Validation (hedging/netting)
├── Section 19 ─ OnChartEvent (emergency stop button handler)
├── Section 20 ─ OnInit
├── Section 21 ─ OnDeinit
└── Section 22 ─ OnTick (main execution loop)
```

---

## Testing Roadmap

### Stage 1 — Compilation ✅
- [ ] Open MetaEditor, compile `HudiGoldScalper.mq5`
- [ ] Verify 0 errors, 0 critical warnings

### Stage 2 — Strategy Tester
- [ ] Run with Preset 1 (ultra-conservative, no grid)
- [ ] Run with Preset 3 (grid enabled)
- [ ] Review drawdown, profit factor, trade count
- [ ] Run with variable spread model
- [ ] Run with real-tick data where available

### Stage 3 — Demo Forward Testing (4–8 weeks)
- [ ] Week 1–2: Scalping only (Preset 1 or 2)
- [ ] Week 3–4: Grid enabled (Preset 3)
- [ ] Document: total trades, win rate, max drawdown, profit factor
- [ ] Test emergency stop button manually
- [ ] Simulate terminal restart mid-session (verify daily state persistence)
- [ ] Test during high-volatility periods (NFP, CPI releases)

### Stage 4 — Live Deployment (only after Stage 3 passes)
- [ ] Set `EnableLiveTrading = true`
- [ ] Start with minimum lot and conservative preset
- [ ] Monitor closely for first 2 weeks

---

## Copyright

© 2024 Hudi-Soft. All rights reserved. Full source code ownership belongs to Hudi-Soft as per project agreement.

This software is provided for proprietary use only. Redistribution without written permission from Hudi-Soft is prohibited.
