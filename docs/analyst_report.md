# Loan portfolio credit-risk review: 31 October 2026

*Prepared for: Credit Risk Committee (fictional bank). Data: synthetic. Author: Emmanuel Siankope*

## Summary
The K2.06 billion loan book is performing within a typical range for a retail and SME lender. The **NPL ratio is 5.2%** and **PAR30 is 6.7%**, and the simplified expected-credit-loss estimate is **K140 million (6.8% of the book)**. Risk is concentrated in **Agriculture and Business lending**, in **borrowers with credit scores below 600**, and in **loans whose instalments exceed half of the borrower's income**. The 2023 and 2024 vintages carry the scars of the 2024 stress period. Single-borrower concentration is low, but 43% of the book is exposed to Lusaka Province.

## 1. Portfolio quality
| | Loans | Balance (K m) | Share of book |
|---|---:|---:|---:|
| Stage 1 (0–29 DPD) | 20,992 | 1,921.9 | 93.3% |
| Stage 2 (30–89 DPD) | 396 | 31.7 | 1.5% |
| Stage 3 (90+ DPD, NPL) | 1,430 | 106.9 | 5.2% |

Of the non-performing balance, 55% has been in default for 180–364 days. Under the 360-day write-off rule, that balance is close to removal from the book, so recovery efforts on these accounts are time-critical.

## 2. Where the risk sits
| Product | Share of book | NPL ratio | Lifetime default rate |
|---|---:|---:|---:|
| Agriculture | 2.2% | 15.9% | 18.8% |
| Business | 20.4% | 12.3% | 17.4% |
| Vehicle | 28.1% | 4.2% | 9.8% |
| Personal | 22.2% | 3.4% | 6.2% |
| Education | 3.4% | 2.6% | 4.3% |
| Mortgage | 23.8% | 1.4% | 5.4% |

The borrower profile, using seasoned loans with at least 12 months on book:
- **Credit score.** Default rates fall from 35.1% (below 550) to 3.4% (700+). The 12-month PD falls from 19.9% to 1.4% and is lower in every successive band.
- **Affordability (DSTI).** Default rates are 7.1% below 20%, 10.0% at 20–34%, 13.3% at 35–49% and **32.3% at 50% and above**. The 50%+ band contains only Business and Agriculture loans (other products are capped at 45%), so part of this gap is a product effect. Within the same product the gradient remains: Business 9.9% → 31.9% and Agriculture 13.3% → 33.2% from the lowest to the highest band (`q15`).
- **Employment.** Default rates are 25.4% for farmers, 20.5% for the self-employed and 9.7% for salaried borrowers.

The branches range from Cairo Road (NPL 3.9%) to Kabwe (6.5%). Kabwe and Kafue, the two weakest, have the highest share of farmer customers, so product mix explains much of the gap.

## 3. Trends
- **Vintages.** At 18 months on book, cumulative default rates were 10.4% for 2021, 10.8% for 2022, **13.9% for 2023** and **12.5% for 2024**.
- **The 2024 shock.** The quarterly agricultural default rate peaked at 11.6% in Q3 2024, against roughly 2% for other products, and has since eased to about 4–5%.

## 4. Losses and provisioning
- **Realised LGD** is 88% on unsecured loans, 65% on salary assignment, 51% on vehicle and **38% on property**. Recoveries average 36%.
- **ECL** comes to K62.2 m in Stage 1, K10.0 m in Stage 2 and K68.1 m in Stage 3, a total of **K140.2 m**. Stage 3 coverage is 64%.
- **Sensitivity (`q16`).** The total is not very sensitive to the assumed Stage 2 PD (K135 m at 25%, K150 m at 100%) because Stage 2 is small. It is more sensitive to the Stage 1 PD (K171 m if PDs are 1.5 times higher, as in a stress year) and to LGD (K164 m at +10 percentage points). All three together give K212 m (10.3% of the book). The provision should be read as a range, not a point.

## 5. Recommendations
1. **Consider a DSTI ceiling of about 50% for Business and Agriculture loans**, in line with the 45% cap on salaried products, or require collateral above that level. The within-product comparison supports this; on real data the bank would first check whether high-DSTI loans differ in other ways (for example size or sector).
2. **Re-price or restrict loans to applicants scoring below 550.** A 20% PD combined with an LGD above 60% implies an expected loss of more than 12% a year, which the current average rate of about 28% covers only narrowly once funding and operating costs are included.
3. **Use weather-indexed crop insurance or seasonal repayment schedules for agricultural loans**, so that one drought year does not drive defaults.
4. **Prioritise collections on the 30–89 DPD bucket (K31.7 m)** and on 180+ DPD accounts approaching write-off.
5. **Monitor regional concentration** (43% in Lusaka Province) alongside the product limits.
6. **Next analytical steps:** collect monthly DPD history to estimate roll rates; build a scorecard (logistic regression) and validate it with the Gini coefficient and KS statistic; add forward-looking macroeconomic scenarios to the ECL.

## Limitations
The data is synthetic, so every relationship above was designed into the generator and the report shows that the method recovers it. The findings are descriptive associations. The ECL is a simplified illustration (no macroeconomic scenarios or discounting, an assumed Stage 2 PD, and a 12-month PD from a single year), and `q16` shows how much it moves with those assumptions. See `methodology.md`.
