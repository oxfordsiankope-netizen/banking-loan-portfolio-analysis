# Interview guide: defending this project

Use this to practise explaining the project out loud. Interviewers rarely ask "what does your SQL do?" They ask "what does this number mean, and what would you do about it?"

## 1. The 60-second pitch
> "I built a credit-risk analysis of a synthetic loan book for a fictional Zambian bank: about 37,000 loans and a K2 billion book. I generated the data in Python with a fixed seed so anyone can reproduce my figures, loaded it into PostgreSQL through a staging-and-cleaning layer, and wrote SQL to measure arrears, the NPL ratio, vintage performance, concentration and expected credit loss. I then recalculated the key metrics independently in pandas, with automated tests confirming the two agree. The main finding is that risk is concentrated in Agriculture and Business lending, and in borrowers with high debt-to-income ratios, so I recommended an affordability cap and changes to agricultural repayment structures."

**Be upfront that the data is synthetic.** Say why: real customer data can't be published, and synthetic data lets you show the full method and make it reproducible. Interviewers respect that honesty. Don't present the findings as facts about Zambian banks.

## 2. Concepts you must be able to explain

**Days past due (DPD)**: how many days the oldest unpaid instalment is overdue. It is the basis of every arrears measure.

**PAR30 versus the NPL ratio**: both divide an arrears balance by the gross loan book. PAR30 counts loans 30+ days overdue, and the NPL ratio counts loans 90+ days overdue. PAR30 is the *early warning*, because today's 30–89 DPD loans are tomorrow's NPLs. In this book, PAR30 is 6.7% and the NPL ratio is 5.2%, so 1.5% of the book is in the early-arrears pipeline.

**Why 90 days?** It is the standard default backstop in Basel and IFRS 9. Central banks, including the Bank of Zambia, classify loans by DPD bands for provisioning. *Read the current BoZ classification and provisioning directive before your interview, so you can quote it accurately.*

**Balance-based versus count-based ratios**: a ratio by count treats a K5,000 loan the same as a K2 million mortgage. Banks report NPL ratios by **balance** because balance is what's at risk. Always say which denominator you used.

**Lifetime default rate versus NPL ratio**: the lifetime default rate (10.9%) counts every loan that *ever* defaulted, including those written off and removed. The NPL ratio (5.2%) describes *today's* book. Write-offs bring the NPL ratio down without any loss being avoided.

**Vintage analysis**: group loans by disbursement period and track cumulative defaults by **months on book**. This compares cohorts at the same age, so it isolates underwriting quality and economic conditions from portfolio growth. *Right-censoring*: a young cohort can't show defaults it hasn't had time to have yet, so each curve stops where its data ends.

**Why the quarterly default rate uses loans "performing at the start of the quarter"**: that is the population that could actually default in the quarter. Closed and already-defaulted loans are excluded from the denominator.

**PD, LGD, EAD and ECL**: Expected Loss = PD × LGD × EAD.
- *PD*: probability of default over a horizon. Here it is measured as an observed cohort: loans performing a year ago, and the share of them that defaulted since.
- *LGD*: the share of exposure lost after recoveries. It is lower when there is collateral (38% for property, 88% for unsecured).
- *EAD*: the balance at the time of default.

**IFRS 9 stages**: Stage 1 (performing) uses a 12-month ECL. Stage 2 (significant increase in credit risk, presumed at 30+ DPD) uses a lifetime ECL. Stage 3 (credit-impaired, 90+ DPD) uses a lifetime ECL with PD = 100%.

**Coverage ratio**: provisions ÷ the exposure they cover. Stage 3 coverage of 64% means the bank expects to lose about two-thirds of its NPL balance.

**Concentration and HHI**: the HHI is the sum of squared percentage shares. Eight equal branches would give 1,250. Above 2,500 is considered concentrated. Concentration matters because one shock (a single large borrower failing, or a regional drought) can hit a large part of the book at once.

**Risk-based pricing**: riskier borrowers pay higher rates. That is why default rates rise with the interest-rate band; it is **not** evidence that high rates *cause* default. This is a classic correlation-versus-causation question.

**DSTI (debt-service-to-income)**: the monthly instalment divided by monthly income. It is the core affordability test in retail credit.

## 3. Likely questions and strong answers
**"How do you know your numbers are right?"** "Three layers of checks. Database constraints reject impossible records. Nine reconciliation queries check totals across tables and layers. And I recalculated the key metrics independently in pandas, with thirteen tests that must match the SQL to two decimal places, including the ECL."

**"What data-quality problems did you find?"** "There were twelve duplicate loan rows, which I removed because they would have double-counted exposure. Sixty product labels had inconsistent case or spacing, which I standardised. Forty customers had no income recorded. I kept them, because their loans are real exposures, but excluded them from the affordability analysis."

**"Which branch would you worry about?"** "Kabwe has the highest NPL ratio at 6.5%. But before blaming branch management, I'd control for product mix, because Kabwe has more farmers and agriculture is the riskiest product. I'd compare NPL ratios *within* each product across branches."

**"Your 2023 vintage looks bad. Why?"** "Its peak-risk months, roughly 6 to 18 months on book, fell during the 2024 stress period. To separate underwriting quality from the economy, I'd compare vintages excluding agriculture, or model default with both vintage and calendar-time effects."

**"What would you do next?"** "Get monthly DPD history so I can build roll-rate (transition) matrices. Build a logistic-regression scorecard and validate it with the Gini coefficient and KS statistic. And add forward-looking macroeconomic scenarios, such as inflation, the exchange rate and the policy rate, to the ECL."

**"Isn't your DSTI result just a product effect?"** "Partly, and I checked. Only Business and Agriculture loans can go above 45% DSTI, so the across-the-book comparison mixes the two. Within Business alone, the default rate still rises from about 10% below 20% DSTI to about 32% at 50% and above. So affordability matters even holding product fixed. It is still an association: on real data I'd also look at loan size and sector."

**"How confident are you in the K140 million provision?"** "Not very, as a point estimate, and I show why. The Stage 2 PD is an assumption, and the 12-month PD comes from one year. In my sensitivity table the total runs from about K135 million to K212 million. The biggest drivers are the Stage 1 PD and the LGD, not the Stage 2 assumption, because Stage 2 is only 1.5% of the book. A real IFRS 9 model would add forward-looking macro scenarios and discounting."

**"Explain a window function you used."** "In the top-borrowers query I used `SUM(share) OVER (ORDER BY exposure_rank)` to build a running cumulative share. That showed the 20 largest borrowers hold only 2.3% of the book."

**"Why synthetic data?"** "Real loan data is confidential. A synthetic generator let me build a realistic book with balances, arrears and write-offs, publish everything, and let anyone reproduce my exact figures."

## 4. Practise before interviews
1. Run the pipeline yourself from a fresh database and confirm the headline figures.
2. Change the seed in `generate_data.py`, rerun everything, and confirm that all checks still pass while the figures change slightly. Be ready to explain why.
3. Calculate one branch's NPL ratio by hand from `results/q05_risk_by_branch.csv`.
4. Explain each SQL file in two sentences without looking at it.
5. Be ready to say which parts you wrote and which you built with help, and make sure you can explain every line.
