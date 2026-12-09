"""
Cross-checks: pandas recalculation from raw CSVs must match the SQL outputs in results/.
Run:  pytest -q
"""
from pathlib import Path
import sys

import numpy as np
import pandas as pd
import pytest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))
import portfolio_metrics as pm  # noqa: E402

RESULTS = ROOT / "results"


@pytest.fixture(scope="module")
def df():
    return pm.load_clean()


def overview():
    o = pd.read_csv(RESULTS / "q03_portfolio_overview.csv")
    return dict(zip(o.metric, o.value))


def test_cleaning_removes_duplicates_and_keeps_every_loan(df):
    raw = pd.read_csv(ROOT / "data/raw/loans.csv")
    assert len(df) == raw.loan_id.nunique()
    assert df.loan_id.is_unique


def test_headline_counts(df):
    o = overview()
    assert len(df) == o["Loans ever disbursed (2021 to Sep 2026)"]
    assert df.is_on_book.sum() == o["Loans on book at snapshot"]
    assert (df.loan_status == "Non-performing").sum() == o["Non-performing loans"]


def test_npl_and_par_ratios_match_sql(df):
    o = overview()
    assert round(100 * pm.npl_ratio(df), 2) == pytest.approx(o["NPL ratio (90+ DPD)"], abs=0.005)
    assert round(100 * pm.par(df, 30), 2) == pytest.approx(o["PAR30 ratio"], abs=0.005)
    assert round(df.loc[df.is_on_book, "outstanding_balance"].sum() / 1e6, 2) == pytest.approx(
        o["Gross loan book (outstanding balance)"], abs=0.005)


def test_branch_npl_ratios_match_sql(df):
    sql = pd.read_csv(RESULTS / "q05_risk_by_branch.csv").set_index("branch_name").npl_ratio_pct
    py = (100 * pm.ratio_by(df, "branch_name", 90)).round(2)
    pd.testing.assert_series_equal(py.sort_index(), sql.sort_index(), check_names=False, atol=0.005)


def test_hhi_matches_sql(df):
    sql = pd.read_csv(RESULTS / "q11_concentration_hhi.csv").set_index("dimension").hhi
    assert round(pm.hhi_by(df, "product"), 1) == pytest.approx(sql["Product"], abs=0.05)
    assert round(pm.hhi_by(df, "branch_name"), 1) == pytest.approx(sql["Branch"], abs=0.05)


def test_pd_table_matches_sql_and_rank_orders(df):
    sql = pd.read_csv(RESULTS / "q14_pd_by_score_band.csv").set_index("score_band").pd_12m_pct
    py = (100 * pm.pd_12m(df)).round(2)
    pd.testing.assert_series_equal(py.sort_index(), sql.sort_index(), check_names=False, atol=0.005)
    assert py.sort_index().is_monotonic_decreasing, "PD should fall as credit score improves"


def test_vintage_curves_match_sql(df):
    sql = pd.read_csv(RESULTS / "q08_vintage_curves.csv")
    py = pm.vintage_curve(df)
    merged = sql.merge(py, on=["vintage_year", "months_on_book"], suffixes=("_sql", "_py"))
    assert len(merged) == len(sql) == len(py)
    assert np.allclose(merged.cumulative_default_rate_pct_sql, merged.cumulative_default_rate_pct_py.round(2), atol=0.005)


def test_balance_rules(df):
    closed = df.loan_status.isin(["Closed", "Written off"])
    assert (df.loc[closed, "outstanding_balance"] == 0).all()
    assert (df.loc[df.loan_status == "Non-performing", "days_past_due"] >= 90).all()
    assert (df.outstanding_balance <= df.principal_amount + 0.01).all()
