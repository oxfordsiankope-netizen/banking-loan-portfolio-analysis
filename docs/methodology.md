# Methodology

## 1. Data generation (why synthetic, and how)
No real customer-level banking data may be published. A seeded generator (`src/generate_data.py`, seed `20261031`) creates a realistic loan book so that every step can be reproduced exactly. Each loan is simulated **month by month** from disbursement to the snapshot date:

- **Default hazard.** Each month the loan may miss an instalment and never cure. Once that miss is 90 days old, the loan is in **default**. The monthly hazard rises with a lower credit score, a higher debt-service-to-income ratio (DSTI = instalment ÷ monthly income), riskier products (Agriculture, Business), and the absence of collateral.
- **Seasoning.** The hazard follows a curve that peaks at around 9–12 months on book, which is the typical shape for retail loans.
- **Stress overlay.** In calendar 2024 the hazard is multiplied by 2.6 for Agriculture and 1.25 for all other products. This is a teaching device for vintage and time-trend analysis, not a calibration to real events.
- **Prepayment.** Each month a loan has a 0.45% chance of being repaid early.
- **Pricing.** Rate = 14% reference + product spread + 1.5 percentage points for every 50 score points below 650 + noise. This is risk-based pricing.
- **Underwriting rule.** Principal is capped so that DSTI is at most 45% for salaried products and 80% for Business and Agriculture.
- **Non-performing loans.** Interest stops accruing. Loans are **written off 360 days after default**, with a partial recovery that depends on collateral.

## 2. Snapshot statuses
| Status | Meaning | On balance sheet? |
|---|---|---|
| Current | 0 days past due | yes |
| Arrears | 1–89 DPD | yes |
| Non-performing | 90+ DPD, not yet written off | yes |
| Written off | removed after 360 days in default; balance 0 | no |
| Closed | repaid at maturity or prepaid; balance 0 | no |

## 3. Metric definitions
| Metric | Formula | Notes |
|---|---|---|
| Gross loan book | Σ outstanding balance of Current + Arrears + Non-performing | denominator for all balance ratios |
| PAR*n* | Σ balance with DPD ≥ *n* ÷ gross book | PAR30 is the early-warning measure |
| NPL ratio | Σ balance with DPD ≥ 90 ÷ gross book | 90 DPD is the widely used Basel / IFRS 9 default backstop |
| Lifetime default rate | loans ever 90+ DPD ÷ loans disbursed | count-based; includes written-off loans |
| Seasoned default rate | the same, restricted to loans with 12+ months on book | prevents young loans diluting the rate |
| Vintage curve | for cohort *v* and age *m*: share of the cohort's loans that defaulted within *m* months of disbursement | shown only where every loan in the cohort has reached age *m* (right-censoring) |
| Quarterly default rate | new defaults in the quarter ÷ loans performing at the start of the quarter | the exposed population excludes closed and defaulted loans |
| 12-month PD | of loans performing on 31 Oct 2025, the share that defaulted by 31 Oct 2026 | an observed cohort PD, by score band |
| LGD | 1 − recoveries ÷ exposure at default, on written-off loans | realised (workout) LGD, by collateral |
| ECL | Σ PD × LGD × EAD | Stage 1: 12-month PD; Stage 2: 50% (assumption); Stage 3: 100%. Sensitivity to these choices in `q16` |
| 12-month default rate | loans that reached 90+ DPD within 12 months of disbursement ÷ seasoned loans | same time at risk for every loan; used in `q15` |
| HHI | Σ (share %)² | rule of thumb: under 1,500 unconcentrated, 1,500–2,500 moderate, over 2,500 concentrated |

## 4. IFRS 9 staging (simplified)
Stage 1 = 0–29 DPD, Stage 2 = 30–89 DPD (the 30-DPD rebuttable presumption of a significant increase in credit risk), Stage 3 = 90+ DPD (credit-impaired). A real bank would also use qualitative triggers, a watch-list and forward-looking information.

## 5. Validation
1. **Database constraints** reject impossible records, such as a non-performing loan with fewer than 90 DPD, or a closed loan with a balance.
2. **`q01`** documents every raw-data problem and the action taken.
3. **`q02`** runs nine reconciliation assertions: row counts across layers, totals by branch versus overall, balances only on live loans, and write-off arithmetic.
4. **`tests/test_metrics.py`** recalculates the NPL ratio, PAR30, branch and product ratios, HHI, the PD table, the vintage curves, LGD, ECL by stage, the ECL sensitivity table and the within-product DSTI rates independently in pandas, and requires them to match the SQL to 0.01 (13 tests).
5. **Checks on interpretation.** `q15` tests whether the DSTI finding survives holding product fixed (it does). `q16` shows how the ECL moves with its assumptions.

## 6. Interpretation rules
- All results are **descriptive associations**. No segment difference is presented as causal.
- Higher default rates in higher interest-rate bands reflect **risk-based pricing** (riskier borrowers are charged more), not evidence that rates cause default.
- Because the data is synthetic, the findings show that the method recovers the relationships built into the generator.
