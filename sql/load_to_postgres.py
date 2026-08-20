"""
Load RMCL data into PostgreSQL and export Power BI-ready CSV datasets.
Falls back to CSV-only export when PostgreSQL is unavailable.
"""

import glob
import os
import sys

import pandas as pd

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(PROJECT_ROOT, "algorithm"))
from rmcl_config import INITIAL_BALANCE

DB_USER = os.environ.get("PG_USER", "postgres")
DB_PASS = os.environ.get("PG_PASS", "password")
DB_HOST = os.environ.get("PG_HOST", "localhost")
DB_PORT = os.environ.get("PG_PORT", "5432")
DB_NAME = os.environ.get("PG_DB", "rmcl_db")

CYCLE_FILE = os.path.join(PROJECT_ROOT, "data/output/cycle_results.csv")
SUMMARY_FILE = os.path.join(PROJECT_ROOT, "data/output/analytics_summary.csv")
MOVEMENT_DIR = os.path.join(PROJECT_ROOT, "data/processed/xauusd_movement")
POWERBI_DIR = os.path.join(PROJECT_ROOT, "powerbi/data")
SCHEMA_FILE = os.path.join(PROJECT_ROOT, "sql/rmcl_analysis.sql")


def export_powerbi_csvs(cycles: pd.DataFrame, tick_count: int):
    os.makedirs(POWERBI_DIR, exist_ok=True)

    cycles = cycles.copy()
    cycles["start_time"] = pd.to_datetime(cycles["start_time"])
    cycles["end_time"] = pd.to_datetime(cycles["end_time"])
    cycles = cycles.sort_values("cycle_id")
    cycles["cumulative_pnl"] = cycles["profit_loss"].cumsum()
    cycles["balance"] = INITIAL_BALANCE + cycles["cumulative_pnl"]

    cycles.to_csv(os.path.join(POWERBI_DIR, "cycle_results.csv"), index=False)

    if os.path.exists(SUMMARY_FILE):
        summary = pd.read_csv(SUMMARY_FILE)
    else:
        total = len(cycles)
        summary = pd.DataFrame(
            [
                ("total_ticks", tick_count, "count"),
                ("completed_cycles", total, "count"),
                ("recovery_pct", round((cycles["cycle_type"] == "RECOVERY").mean(), 4), "ratio"),
                ("total_profit", round(cycles["profit_loss"].sum(), 2), "currency"),
            ],
            columns=["metric", "value", "unit"],
        )
    summary.to_csv(os.path.join(POWERBI_DIR, "analytics_summary.csv"), index=False)

    daily = (
        cycles.groupby(cycles["end_time"].dt.date)
        .agg(
            completed_cycles=("cycle_id", "count"),
            recovery_cycles=("cycle_type", lambda s: (s == "RECOVERY").sum()),
            trend_cycles=("cycle_type", lambda s: (s == "TREND").sum()),
            daily_profit=("profit_loss", "sum"),
            avg_profit=("profit_loss", "mean"),
            max_oscillation=("oscillation_count", "max"),
        )
        .reset_index()
        .rename(columns={"end_time": "trade_date"})
    )
    daily.to_csv(os.path.join(POWERBI_DIR, "daily_performance.csv"), index=False)

    osc = (
        cycles.groupby("oscillation_count")
        .size()
        .reset_index(name="frequency")
    )
    osc["probability"] = osc["frequency"] / osc["frequency"].sum()
    osc.to_csv(os.path.join(POWERBI_DIR, "oscillation_stats.csv"), index=False)

    breakdown = (
        cycles.groupby(["cycle_type", "net_direction"])
        .agg(
            cycle_count=("cycle_id", "count"),
            total_profit=("profit_loss", "sum"),
            avg_profit=("profit_loss", "mean"),
            avg_d_points=("d_distance_points", "mean"),
        )
        .reset_index()
    )
    breakdown.to_csv(os.path.join(POWERBI_DIR, "cycle_type_breakdown.csv"), index=False)

    movement_files = glob.glob(os.path.join(MOVEMENT_DIR, "*.csv"))
    if movement_files:
        mov = pd.read_csv(movement_files[0])
        step = max(1, len(mov) // 100_000)
        mov_sample = mov.iloc[::step].copy()
        mov_sample.to_csv(os.path.join(POWERBI_DIR, "tick_movement_sample.csv"), index=False)
        stats = pd.DataFrame(
            [
                {
                    "total_ticks": len(mov),
                    "avg_movement_pts": mov["movement_pts"].abs().mean(),
                    "max_movement_pts": mov["movement_pts"].abs().max(),
                    "freq_large_moves_50pts": (mov["movement_pts"].abs() >= 50).mean(),
                    "freq_large_moves_100pts": (mov["movement_pts"].abs() >= 100).mean(),
                }
            ]
        )
        stats.to_csv(os.path.join(POWERBI_DIR, "movement_stats.csv"), index=False)

    print(f"Exported Power BI datasets to {POWERBI_DIR}")


def load_postgres(cycles: pd.DataFrame, summary: pd.DataFrame):
    from sqlalchemy import create_engine, text

    engine = create_engine(f"postgresql://{DB_USER}:{DB_PASS}@{DB_HOST}:{DB_PORT}/{DB_NAME}")

    with engine.connect() as conn:
        if os.path.exists(SCHEMA_FILE):
            sql = SCHEMA_FILE.read_text(encoding="utf-8")
            for stmt in sql.split(";"):
                stmt = stmt.strip()
                if stmt and not stmt.startswith("--"):
                    conn.execute(text(stmt))
            conn.commit()

    cycles.to_sql("cycle_results", engine, if_exists="replace", index=False)
    print(f"Loaded {len(cycles)} rows into cycle_results")

    if summary is not None:
        summary.to_sql("rmcl_analytics_summary", engine, if_exists="replace", index=False)
        print(f"Loaded {len(summary)} rows into rmcl_analytics_summary")

    movement_files = glob.glob(os.path.join(MOVEMENT_DIR, "*.csv"))
    if movement_files:
        with engine.connect() as conn:
            conn.execute(text("TRUNCATE tick_data"))
            conn.commit()
        for file in movement_files:
            df_ticks = pd.read_csv(file)
            df_ticks["datetime"] = pd.to_datetime(df_ticks["datetime"])
            df_ticks.to_sql("tick_data", engine, if_exists="append", index=False)
            print(f"Loaded {len(df_ticks)} ticks from {os.path.basename(file)}")

    with engine.connect() as conn:
        for view_sql in [
            "CREATE OR REPLACE VIEW v_daily_performance AS "
            "SELECT DATE(end_time) AS trade_date, COUNT(*) AS completed_cycles, "
            "SUM(CASE WHEN cycle_type = 'RECOVERY' THEN 1 ELSE 0 END) AS recovery_cycles, "
            "SUM(CASE WHEN cycle_type = 'TREND' THEN 1 ELSE 0 END) AS trend_cycles, "
            "SUM(profit_loss) AS daily_profit, AVG(profit_loss) AS avg_profit_per_cycle, "
            "MAX(oscillation_count) AS max_oscillation FROM cycle_results GROUP BY DATE(end_time)",
        ]:
            conn.execute(text(view_sql))
        conn.commit()

    print(f"PostgreSQL load complete: {DB_NAME}@{DB_HOST}")


def main():
    if not os.path.exists(CYCLE_FILE):
        print(f"Missing {CYCLE_FILE}. Run: python algorithm/run_rmcl_backtest.py")
        return

    cycles = pd.read_csv(CYCLE_FILE)
    summary = pd.read_csv(SUMMARY_FILE) if os.path.exists(SUMMARY_FILE) else None

    movement_files = glob.glob(os.path.join(MOVEMENT_DIR, "*.csv"))
    tick_count = 2_960_875
    if movement_files:
        tick_count = sum(len(pd.read_csv(f)) for f in movement_files)

    export_powerbi_csvs(cycles, tick_count)

    try:
        load_postgres(cycles, summary)
    except Exception as e:
        print(f"PostgreSQL unavailable ({e}). CSV exports in powerbi/data/ are ready for Power BI.")


if __name__ == "__main__":
    main()
