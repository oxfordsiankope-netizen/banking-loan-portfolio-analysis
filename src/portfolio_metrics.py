"""
Reusable pandas functions that recalculate the key portfolio metrics directly
from the raw CSV files, independently of PostgreSQL.

They serve two purposes:
  * the notebook uses them for analysis and charts;
  * tests/test_metrics.py compares them with the SQL outputs in results/,
    so a mistake in either the SQL or the Python is caught (two independent
    calculations must agree).
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
ON_BOOK = ["Current", "Arrears", "Non-performing"]
PRODUCTS = ["Personal", "Business", "Agriculture", "Vehicle", "Education", "Mortgage"]


def load_clean(raw_dir: Path = RAW) -> pd.DataFrame:
    """Load raw CSVs, apply the same cleaning rules as sql/02, return one row per loan."""
    dates = ["disbursement_date"]
    loans = pd.read_csv(raw_dir / "loans.csv", parse_dates=dates)
    perf = pd.read_csv(
        raw_dir / "loan_performance.csv",
        parse_dates=["snapshot_date", "default_date", "write_off_date", "closed_date"],
    )
    cust = pd.read_csv(raw_dir / "customers.csv", parse_dates=["customer_since"])
    branches = pd.read_csv(raw_dir / "branches.csv")

    loans = loans.drop_duplicates(subset="loan_id", keep="first")        # rule 2
    loans["product"] = loans["product"].str.strip().str.title()          # rule 3
    assert loans["product"].isin(PRODUCTS).all(), "unexpected product label"

    df = (
        loans.merge(perf, on="loan_id", how="inner", validate="one_to_one")
        .merge(cust.drop(columns="branch_id"), on="customer_id", how="inner", validate="many_to_one")
        .merge(branches, on="branch_id", how="inner", validate="many_to_one")
    )
    df["is_on_book"] = df.loan_status.isin(ON_BOOK)
    df["ever_defaulted"] = df.default_date.notna()
    df["dsti"] = df.monthly_instalment / df.monthly_income
    df["score_band"] = pd.cut(
        df.credit_score, [0, 549, 599, 649, 699, 1000],
        labels=["1. <550", "2. 550-599", "3. 600-649", "4. 650-699", "5. 700+"],
    ).astype(str)
    return df


def balance_ratio(df: pd.DataFrame, min_dpd: int) -> float:
    """Share of the on-book balance that is at least `min_dpd` days past due (PAR / NPL)."""
    book = df.loc[df.is_on_book, "outstanding_balance"].sum()
    bad = df.loc[df.is_on_book & (df.days_past_due >= min_dpd), "outstanding_balance"].sum()
    return bad / book


def npl_ratio(df: pd.DataFrame) -> float:
    return balance_ratio(df, 90)


def par(df: pd.DataFrame, days: int = 30) -> float:
    return balance_ratio(df, days)


def ratio_by(df: pd.DataFrame, by: str, min_dpd: int) -> pd.Series:
    return df.groupby(by).apply(lambda g: balance_ratio(g, min_dpd), include_groups=False)


def hhi(shares_pct: pd.Series) -> float:
    """Herfindahl-Hirschman Index from shares expressed in percent (0-100)."""
    return float((shares_pct ** 2).sum())


def hhi_by(df: pd.DataFrame, by: str) -> float:
    bal = df[df.is_on_book].groupby(by).outstanding_balance.sum()
    return hhi(100 * bal / bal.sum())


def pd_12m(df: pd.DataFrame, as_of: str = "2025-10-31", by: str = "score_band") -> pd.Series:
    """Observed 12-month PD: of loans performing on `as_of`, share defaulting in the next 12 months."""
    t0 = pd.Timestamp(as_of)
    t1 = t0 + pd.DateOffset(years=1)
    performing = df[
        (df.disbursement_date <= t0)
        & (df.default_date.isna() | (df.default_date > t0))
        & (df.closed_date.isna() | (df.closed_date > t0))
    ]
    hit = performing.default_date.gt(t0) & performing.default_date.le(t1)
    return hit.groupby(performing[by]).mean()


def vintage_curve(df: pd.DataFrame, months: np.ndarray = np.arange(3, 61, 3)) -> pd.DataFrame:
    """Cumulative default rate by disbursement year and months on book, censored like q08."""
    snap = df.snapshot_date.max()
    out = []
    for year, g in df.groupby(df.disbursement_date.dt.year):
        for m in months:
            if g.disbursement_date.max() + pd.DateOffset(months=int(m)) > snap:
                continue
            horizon = g.disbursement_date + pd.DateOffset(months=int(m))
            out.append((year, m, len(g), (g.default_date <= horizon).mean() * 100))
    return pd.DataFrame(out, columns=["vintage_year", "months_on_book", "loans", "cumulative_default_rate_pct"])


def realised_lgd(df: pd.DataFrame, by: str = "collateral_type") -> pd.Series:
    """Workout LGD on written-off loans: 1 - recoveries / exposure at default."""
    wo = df[df.loan_status == "Written off"]
    g = wo.groupby(by)
    return 1 - g.recovered_amount.sum() / g.exposure_at_default.sum()


def ifrs9_stage(df: pd.DataFrame) -> pd.Series:
    """Simplified DPD-backstop staging for on-book loans (NaN for loans off the book)."""
    stage = np.select([df.days_past_due >= 90, df.days_past_due >= 30], [3, 2], 1).astype(float)
    return pd.Series(np.where(df.is_on_book, stage, np.nan), index=df.index)


def ecl(df: pd.DataFrame, stage2_pd: float = 0.50, stage1_mult: float = 1.0, lgd_add: float = 0.0) -> pd.DataFrame:
    """Loan-level ECL = PD x LGD x EAD for on-book loans, with the same inputs as q13/q16."""
    book = df[df.is_on_book].copy()
    stage = ifrs9_stage(book)
    pd1 = book.score_band.map(pd_12m(df))
    book["stage"] = stage.astype(int)
    book["pd"] = np.where(stage == 1, np.minimum(pd1 * stage1_mult, 1),
                          np.where(stage == 2, stage2_pd, 1.0))
    book["lgd"] = np.minimum(book.collateral_type.map(realised_lgd(df)) + lgd_add, 1)
    book["ecl"] = book.outstanding_balance * book["pd"] * book["lgd"]
    return book[["loan_id", "stage", "outstanding_balance", "pd", "lgd", "ecl"]]
