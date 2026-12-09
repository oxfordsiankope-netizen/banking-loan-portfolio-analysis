"""
Generate the synthetic loan-book extract used in this project.

The bank, customers and loans are fictional. The generator is seeded, so running
it again produces byte-identical CSV files and therefore identical results.

Design choices (documented so they can be defended in an interview):

* Each loan is simulated month by month from disbursement to the snapshot date.
  In each month it can (a) miss an instalment and never cure, which becomes a
  default once it reaches 90 days past due (DPD), or (b) prepay in full.
* The monthly default hazard depends on credit score, debt-service-to-income
  (DSTI), product and collateral, and follows a seasoning curve that peaks
  around 9-12 months on book. This is what makes vintage analysis meaningful.
* A synthetic stress overlay raises Agriculture defaults during 2024 and all
  products slightly during 2024. It is a teaching device to show how vintage
  and time-based views reveal shocks. It is NOT a calibration to real data.
* Interest rates are risk-based (higher for weaker scores and riskier
  products), so the rate-band analysis has a genuine relationship to test.
* Non-performing loans stop accruing interest. They are written off after
  360 days in default, with a partial recovery that depends on collateral.
* A small number of realistic data-quality problems are injected into the raw
  extract so the cleaning step has real decisions to document.

Usage:  python src/generate_data.py  [--out data/raw]
"""
from __future__ import annotations

import argparse
from pathlib import Path

import numpy as np
import pandas as pd

SEED = 20261031
SNAPSHOT = np.datetime64("2026-10-31")
N_CUSTOMERS = 20_000

BRANCHES = pd.DataFrame(
    {
        "branch_id": range(1, 9),
        "branch_name": [
            "Lusaka Central", "Cairo Road", "Kafue", "Kitwe",
            "Ndola", "Chingola", "Livingstone", "Kabwe",
        ],
        "city": ["Lusaka", "Lusaka", "Kafue", "Kitwe", "Ndola", "Chingola", "Livingstone", "Kabwe"],
        "province": ["Lusaka", "Lusaka", "Lusaka", "Copperbelt", "Copperbelt", "Copperbelt", "Southern", "Central"],
    }
)
BRANCH_WEIGHTS = np.array([0.18, 0.16, 0.08, 0.14, 0.13, 0.10, 0.11, 0.10])
# Share of customers who are farmers differs by branch (more in rural catchments).
FARMER_SHARE = np.array([0.04, 0.03, 0.22, 0.08, 0.08, 0.10, 0.18, 0.30])

PRODUCTS = ["Personal", "Business", "Agriculture", "Vehicle", "Education", "Mortgage"]
PRODUCT_MIX = {  # by employment type
    "Salaried":      [0.50, 0.08, 0.00, 0.20, 0.15, 0.07],
    "Self-employed": [0.15, 0.58, 0.10, 0.15, 0.00, 0.02],
    "Farmer":        [0.08, 0.10, 0.82, 0.00, 0.00, 0.00],
}
TERM_CHOICES = {
    "Personal": [12, 24, 36, 48, 60],
    "Business": [12, 18, 24, 36, 48],
    "Agriculture": [6, 9, 12, 18, 24],
    "Vehicle": [36, 48, 60],
    "Education": [12, 24, 36, 48],
    "Mortgage": [120, 180, 240],
}
PRODUCT_SPREAD = {"Personal": 12.0, "Business": 10.0, "Agriculture": 9.0, "Vehicle": 8.0, "Education": 9.0, "Mortgage": 5.0}
PRODUCT_RISK = {"Personal": 0.10, "Business": 0.35, "Agriculture": 0.45, "Vehicle": -0.10, "Education": 0.05, "Mortgage": -0.55}
COLLATERAL_RISK = {"Unsecured": 0.30, "Salary assignment": -0.35, "Vehicle": 0.0, "Property": -0.25}
RECOVERY_MEAN = {"Unsecured": 0.12, "Salary assignment": 0.35, "Vehicle": 0.50, "Property": 0.62}
MAX_DSTI = {"Personal": 0.45, "Education": 0.45, "Vehicle": 0.45, "Mortgage": 0.45, "Business": 0.80, "Agriculture": 0.80}
POLICY_BASE_RATE = 14.0  # stylised reference rate for pricing, % p.a.


def _sigmoid(x):
    return 1.0 / (1.0 + np.exp(-x))


def _add_months(day: np.ndarray, months: np.ndarray) -> np.ndarray:
    """Add whole months to dates whose day-of-month is <= 28 (always true here)."""
    m = day.astype("datetime64[M]")
    offset = (day - m.astype("datetime64[D]")).astype(int)
    return (m + months.astype(int)).astype("datetime64[D]") + offset


def make_customers(rng: np.random.Generator) -> pd.DataFrame:
    n = N_CUSTOMERS
    branch_id = rng.choice(BRANCHES.branch_id.to_numpy(), size=n, p=BRANCH_WEIGHTS)
    u = rng.random(n)
    farmer = u < FARMER_SHARE[branch_id - 1]
    self_emp = (~farmer) & (rng.random(n) < 0.36)
    employment = np.where(farmer, "Farmer", np.where(self_emp, "Self-employed", "Salaried"))

    log_med = np.select([employment == "Salaried", employment == "Self-employed"], [np.log(11_000), np.log(9_500)], np.log(5_500))
    income = np.exp(log_med + rng.normal(0, 0.65, n))
    income = np.clip(income, 1_800, 250_000).round(2)

    z = 0.45 * (np.log(income) - 9.1) / 0.65 + rng.normal(0, 0.9, n)
    score = np.clip(np.round(620 + 70 * z), 300, 850).astype(int)
    age = np.clip(np.round(rng.normal(38, 10, n)), 21, 65).astype(int)
    since = np.datetime64("2016-01-01") + rng.integers(0, 3650, n).astype("timedelta64[D]")

    return pd.DataFrame(
        {
            "customer_id": np.arange(100001, 100001 + n),
            "branch_id": branch_id,
            "age": age,
            "employment_type": employment,
            "monthly_income": income,
            "credit_score": score,
            "customer_since": since,
        }
    )


def make_loans(rng: np.random.Generator, cust: pd.DataFrame) -> pd.DataFrame:
    # Loans per customer: some customers hold none (deposit-only), a few are repeat borrowers.
    counts = rng.choice([0, 1, 2, 3, 4, 5], size=len(cust), p=[0.14, 0.32, 0.26, 0.15, 0.08, 0.05])
    loans = cust.loc[cust.index.repeat(counts)].reset_index(drop=True)
    n = len(loans)

    product = np.empty(n, dtype=object)
    for emp, mix in PRODUCT_MIX.items():
        idx = np.flatnonzero(loans.employment_type.to_numpy() == emp)
        product[idx] = rng.choice(PRODUCTS, size=len(idx), p=mix)

    collateral = np.full(n, "Unsecured", dtype=object)
    salaried = loans.employment_type.to_numpy() == "Salaried"
    collateral[(product == "Personal") & salaried] = "Salary assignment"
    collateral[product == "Education"] = "Salary assignment"
    collateral[product == "Vehicle"] = "Vehicle"
    collateral[product == "Mortgage"] = "Property"
    biz = np.isin(product, ["Business", "Agriculture"])
    collateral[biz & (rng.random(n) < np.where(product == "Business", 0.45, 0.25))] = "Property"

    term = np.array([rng.choice(TERM_CHOICES[p]) for p in product])

    # Disbursement: Jan 2021 to Sep 2026, with book growth (more lending in later years),
    # never before the customer relationship started.
    start = np.maximum(loans.customer_since.to_numpy().astype("datetime64[D]"), np.datetime64("2021-01-01"))
    end = np.datetime64("2026-09-28")
    span = (end - start).astype(int)
    frac = rng.random(n) ** 0.75  # skew towards recent dates
    disb = start + (frac * span).astype(int).astype("timedelta64[D]")
    # keep day-of-month <= 28 so that monthly due dates are simple
    dom = disb.astype("datetime64[D]") - disb.astype("datetime64[M]").astype("datetime64[D]")
    disb = disb - np.maximum(dom.astype(int) - 27, 0).astype("timedelta64[D]")

    score = loans.credit_score.to_numpy()
    income = loans.monthly_income.to_numpy()
    rate = (
        POLICY_BASE_RATE
        + np.array([PRODUCT_SPREAD[p] for p in product])
        + (650 - score) / 50 * 1.5
        + rng.normal(0, 1.0, n)
    )
    rate = np.clip(rate, 12.0, 45.0).round(2)
    r = rate / 1200

    # Requested amount by product, then capped by an affordability (DSTI) rule.
    mult = {
        "Personal": (np.log(6), 0.5), "Education": (np.log(4), 0.5), "Business": (np.log(10), 0.8),
        "Agriculture": (np.log(5), 0.7), "Vehicle": (np.log(18), 0.4), "Mortgage": (np.log(60), 0.35),
    }
    mu = np.array([mult[p][0] for p in product])
    sd = np.array([mult[p][1] for p in product])
    requested = income * np.exp(mu + rng.normal(0, 1, n) * sd)
    annuity_factor = r / (1 - (1 + r) ** (-term))
    max_dsti = np.array([MAX_DSTI[p] for p in product])
    max_principal = max_dsti * income / annuity_factor
    principal = np.clip(np.minimum(requested, max_principal), 5_000, None)
    principal = (np.round(principal / 100) * 100).astype(float)
    instalment = (principal * annuity_factor).round(2)

    return pd.DataFrame(
        {
            "loan_id": np.arange(5_000_001, 5_000_001 + n),
            "customer_id": loans.customer_id.to_numpy(),
            "branch_id": loans.branch_id.to_numpy(),
            "product": product,
            "collateral_type": collateral,
            "principal_amount": principal,
            "interest_rate_pct": rate,
            "term_months": term,
            "disbursement_date": disb.astype("datetime64[D]"),
            "monthly_instalment": instalment,
            # carried temporarily for the simulation, dropped before export
            "_score": score,
            "_income": income,
        }
    )


def scheduled_balance(principal, r, term, k):
    """Remaining principal after k scheduled annuity payments."""
    k = np.clip(k, 0, term)
    g = (1 + r) ** k
    gn = (1 + r) ** term
    return np.where(r > 0, principal * (gn - g) / (gn - 1), principal * (1 - k / term))


def simulate_performance(rng: np.random.Generator, loans: pd.DataFrame) -> pd.DataFrame:
    n = len(loans)
    product = loans["product"].to_numpy()
    disb = loans.disbursement_date.to_numpy().astype("datetime64[D]")
    term = loans.term_months.to_numpy()
    principal = loans.principal_amount.to_numpy()
    r = loans.interest_rate_pct.to_numpy() / 1200
    dsti = loans.monthly_instalment.to_numpy() / loans._income.to_numpy()
    zscore = (loans._score.to_numpy() - 620) / 70

    logit = (
        -3.35
        - 0.85 * zscore
        + 3.0 * (dsti - 0.30)
        + np.array([PRODUCT_RISK[p] for p in product])
        + np.array([COLLATERAL_RISK[c] for c in loans.collateral_type])
        + rng.normal(0, 0.35, n)  # unobserved borrower heterogeneity
    )
    pd_annual = _sigmoid(logit)

    mob_at_snapshot = (SNAPSHOT.astype("datetime64[M]") - disb.astype("datetime64[M]")).astype(int)
    horizon = int(min(term.max(), mob_at_snapshot.max()))

    first_missed = np.zeros(n, dtype=int)  # instalment number of the first never-cured miss (0 = none)
    prepaid_at = np.zeros(n, dtype=int)
    alive = np.ones(n, dtype=bool)
    agri = product == "Agriculture"
    for m in range(1, horizon + 1):
        due = _add_months(disb, np.full(n, m))
        in_scope = alive & (m <= term) & (due <= SNAPSHOT)
        if not in_scope.any():
            continue
        season = (m / 10.0) * np.exp(1 - m / 10.0) * 1.35 + 0.25
        year = due.astype("datetime64[Y]").astype(int) + 1970
        stress = np.where(year == 2024, np.where(agri, 2.6, 1.25), 1.0)
        h = 1 - (1 - pd_annual) ** (1 / 12)
        h = np.clip(h * season * stress, 0, 0.5)
        u = rng.random(n)
        dflt = in_scope & (u < h)
        prep = in_scope & ~dflt & (u > 1 - 0.0045)
        first_missed[dflt] = m
        prepaid_at[prep] = m
        alive &= ~(dflt | prep)

    due_first_missed = _add_months(disb, np.maximum(first_missed, 1))
    days_since_miss = (SNAPSHOT - due_first_missed).astype(int)
    has_miss = first_missed > 0

    status = np.full(n, "Current", dtype=object)
    dpd = np.zeros(n, dtype=int)
    balance = np.zeros(n)
    default_date = np.full(n, np.datetime64("NaT", "D"), dtype="datetime64[D]")
    writeoff_date = np.full(n, np.datetime64("NaT", "D"), dtype="datetime64[D]")
    closed_date = np.full(n, np.datetime64("NaT", "D"), dtype="datetime64[D]")
    ead = np.zeros(n)
    recovered = np.zeros(n)
    written_off = np.zeros(n)

    # Balance when payments stopped (exposure at default). Interest is suspended on NPLs.
    bal_at_miss = scheduled_balance(principal, r, term, first_missed - 1)

    # 1) Loans with a never-cured missed instalment
    arrears = has_miss & (days_since_miss < 90)
    npl = has_miss & (days_since_miss >= 90)
    status[arrears] = "Arrears"
    dpd[arrears] = np.maximum(days_since_miss[arrears], 1)
    balance[arrears] = bal_at_miss[arrears]

    default_date[npl] = due_first_missed[npl] + np.timedelta64(90, "D")
    ead[npl] = bal_at_miss[npl]
    wo = npl & (days_since_miss >= 90 + 360)
    still_npl = npl & ~wo
    status[still_npl] = "Non-performing"
    dpd[still_npl] = days_since_miss[still_npl]
    balance[still_npl] = bal_at_miss[still_npl]

    rec_mean = np.array([RECOVERY_MEAN[c] for c in loans.collateral_type])
    rec_rate = rng.beta(rec_mean * 6, (1 - rec_mean) * 6)
    status[wo] = "Written off"
    writeoff_date[wo] = default_date[wo] + np.timedelta64(360, "D")
    recovered[wo] = (ead[wo] * rec_rate[wo]).round(2)
    written_off[wo] = (ead[wo] - recovered[wo]).round(2)
    dpd[wo] = 0
    balance[wo] = 0.0

    # 2) Prepaid or matured
    prepaid = ~has_miss & (prepaid_at > 0)
    status[prepaid] = "Closed"
    closed_date[prepaid] = _add_months(disb[prepaid], prepaid_at[prepaid])
    maturity = _add_months(disb, term)
    matured = ~has_miss & ~prepaid & (maturity <= SNAPSHOT)
    status[matured] = "Closed"
    closed_date[matured] = maturity[matured]

    # 3) Live, performing loans; a few have technical arrears that will cure
    live = status == "Current"
    paid = np.minimum(mob_at_snapshot, term)
    balance[live] = scheduled_balance(principal, r, term, paid)[live]
    tech = live & (rng.random(n) < 0.035)
    status[tech] = "Arrears"
    dpd[tech] = rng.integers(1, 30, tech.sum())
    balance[tech] = scheduled_balance(principal, r, term, paid - 1)[tech]
    late = live & ~tech & (rng.random(n) < 0.006)
    status[late] = "Arrears"
    dpd[late] = rng.integers(30, 60, late.sum())
    balance[late] = scheduled_balance(principal, r, term, paid - 2)[late]

    return pd.DataFrame(
        {
            "loan_id": loans.loan_id.to_numpy(),
            "snapshot_date": SNAPSHOT,
            "loan_status": status,
            "days_past_due": dpd,
            "outstanding_balance": balance.round(2),
            "default_date": default_date,
            "exposure_at_default": np.where(npl, ead.round(2), np.nan),
            "write_off_date": writeoff_date,
            "recovered_amount": np.where(wo, recovered, np.nan),
            "write_off_amount": np.where(wo, written_off, np.nan),
            "closed_date": closed_date,
        }
    )


def inject_quality_issues(rng, customers, loans):
    """Introduce a small, documented set of problems typical of a core-banking extract."""
    customers = customers.copy()
    loans = loans.copy()
    # (a) 40 customers with missing monthly income
    miss = rng.choice(customers.index, 40, replace=False)
    customers.loc[miss, "monthly_income"] = np.nan
    # (b) 60 loans with inconsistent product labels (case / whitespace)
    bad = rng.choice(loans.index, 60, replace=False)
    loans.loc[bad, "product"] = [
        (" " + p.lower()) if i % 2 else p.upper() for i, p in enumerate(loans.loc[bad, "product"])
    ]
    # (c) 12 loan rows duplicated by the extract
    dup = loans.loc[rng.choice(loans.index, 12, replace=False)]
    loans = pd.concat([loans, dup]).sort_values("loan_id", kind="stable").reset_index(drop=True)
    return customers, loans


def main(out: Path) -> None:
    rng = np.random.default_rng(SEED)
    customers = make_customers(rng)
    loans = make_loans(rng, customers)
    perf = simulate_performance(rng, loans)
    loans = loans.drop(columns=["_score", "_income"])
    customers_raw, loans_raw = inject_quality_issues(rng, customers, loans)

    out.mkdir(parents=True, exist_ok=True)
    BRANCHES.to_csv(out / "branches.csv", index=False)
    customers_raw.to_csv(out / "customers.csv", index=False)
    loans_raw.to_csv(out / "loans.csv", index=False)
    perf.to_csv(out / "loan_performance.csv", index=False)
    print(f"customers={len(customers_raw):,} loans(raw)={len(loans_raw):,} performance rows={len(perf):,}")
    print(perf.loan_status.value_counts().to_string())


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--out", type=Path, default=Path(__file__).resolve().parents[1] / "data" / "raw")
    main(ap.parse_args().out)
