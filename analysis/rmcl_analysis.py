"""
RMCL Matplotlib analysis — generates all plots required for the resume pipeline.
Run after: python algorithm/run_rmcl_backtest.py
"""

import os
import sys

import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
import seaborn as sns

PROJECT_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(PROJECT_ROOT, "algorithm"))
from rmcl_config import INITIAL_BALANCE, POINT_VALUE

RESULTS_FILE = os.path.join(PROJECT_ROOT, "data/output/cycle_results.csv")
MOVEMENT_GLOB = os.path.join(PROJECT_ROOT, "data/processed/xauusd_movement/part-*.csv")
RAW_FILE = os.path.join(PROJECT_ROOT, "data/raw/xauusd-tick-2026-07-01-2026-07-14.csv")
PLOTS_DIR = os.path.join(PROJECT_ROOT, "analysis/plots")
SUMMARY_FILE = os.path.join(PROJECT_ROOT, "data/output/analytics_summary.csv")


def load_movement_sample(max_rows: int = 120_000) -> pd.DataFrame:
    import glob

    files = glob.glob(MOVEMENT_GLOB)
    if files:
        df = pd.read_csv(files[0], nrows=max_rows)
        df["datetime"] = pd.to_datetime(df["datetime"])
        return df

    raw = pd.read_csv(RAW_FILE, nrows=max_rows)
    raw["datetime"] = pd.to_datetime(raw["timestamp"], unit="ms")
    raw["midPrice"] = (raw["askPrice"] + raw["bidPrice"]) / 2.0
    raw["movement_pts"] = raw["midPrice"].diff().abs() / POINT_VALUE
    return raw


def build_analytics_summary(cycles: pd.DataFrame, tick_count: int) -> pd.DataFrame:
    total = len(cycles)
    recovery = (cycles["cycle_type"] == "RECOVERY").sum()
    trend = (cycles["cycle_type"] == "TREND").sum()
    trend_buy = ((cycles["cycle_type"] == "TREND") & (cycles["net_direction"] == 1)).sum()
    trend_sell = ((cycles["cycle_type"] == "TREND") & (cycles["net_direction"] == -1)).sum()

    def p_osc(min_o: int) -> float:
        return round((cycles["oscillation_count"] >= min_o).sum() / total, 4) if total else 0.0

    rows = [
        ("total_ticks", tick_count, "count"),
        ("completed_cycles", total, "count"),
        ("recovery_pct", round(recovery / total, 4) if total else 0, "ratio"),
        ("trend_buy_cycles", trend_buy, "count"),
        ("trend_sell_cycles", trend_sell, "count"),
        ("trend_cycles", trend, "count"),
        ("recovery_cycles", recovery, "count"),
        ("total_profit", round(cycles["profit_loss"].sum(), 2), "currency"),
        ("final_balance", round(INITIAL_BALANCE + cycles["profit_loss"].sum(), 2), "currency"),
        ("avg_profit_per_cycle", round(cycles["profit_loss"].mean(), 4), "currency"),
        ("max_oscillation", int(cycles["oscillation_count"].max()), "count"),
        ("p_o_ge_3", p_osc(3), "ratio"),
        ("p_o_eq_4", round((cycles["oscillation_count"] == 4).sum() / total, 4) if total else 0, "ratio"),
        ("p_o_eq_5", round((cycles["oscillation_count"] == 5).sum() / total, 4) if total else 0, "ratio"),
        ("p_o_eq_6", round((cycles["oscillation_count"] == 6).sum() / total, 4) if total else 0, "ratio"),
        ("avg_d_points", round(cycles["d_distance_points"].mean(), 1), "points"),
        ("min_d_points", round(cycles["d_distance_points"].min(), 1), "points"),
        ("max_d_points", round(cycles["d_distance_points"].max(), 1), "points"),
    ]
    return pd.DataFrame(rows, columns=["metric", "value", "unit"])


def main():
    if not os.path.exists(RESULTS_FILE):
        print(f"Results file {RESULTS_FILE} not found. Run simulation first.")
        return

    os.makedirs(PLOTS_DIR, exist_ok=True)
    sns.set_theme(style="whitegrid")

    cycles = pd.read_csv(RESULTS_FILE)
    cycles["start_time"] = pd.to_datetime(cycles["start_time"])
    cycles["end_time"] = pd.to_datetime(cycles["end_time"])
    cycles = cycles.sort_values("cycle_id").reset_index(drop=True)
    cycles["cumulative_pnl"] = cycles["profit_loss"].cumsum()
    cycles["balance"] = INITIAL_BALANCE + cycles["cumulative_pnl"]

    movement = load_movement_sample()
    import glob

    movement_files = glob.glob(MOVEMENT_GLOB)
    tick_count = sum(len(pd.read_csv(f, usecols=["timestamp"])) for f in movement_files) if movement_files else 2_960_875

    summary = build_analytics_summary(cycles, tick_count)
    summary.to_csv(SUMMARY_FILE, index=False)
    print(f"Saved analytics summary to {SUMMARY_FILE}")

    # 1. Price movement (sampled mid-price over time)
    fig, ax = plt.subplots(figsize=(14, 5))
    step = max(1, len(movement) // 5000)
    sample = movement.iloc[::step]
    ax.plot(sample["datetime"], sample["midPrice"], linewidth=0.6, color="#1f77b4")
    ax.set_title("XAUUSD Mid-Price Movement (July 1–14 Sample)")
    ax.set_xlabel("Time")
    ax.set_ylabel("Mid Price")
    fig.tight_layout()
    fig.savefig(os.path.join(PLOTS_DIR, "price_movement.png"), dpi=120)
    plt.close()

    # 2. Cycle type distribution
    fig, ax = plt.subplots(figsize=(8, 6))
    sns.countplot(data=cycles, x="cycle_type", hue="cycle_type", palette="Set2", ax=ax, legend=False)
    ax.set_title("Cycle Type Distribution")
    ax.set_xlabel("Cycle Type")
    ax.set_ylabel("Count")
    fig.tight_layout()
    fig.savefig(os.path.join(PLOTS_DIR, "cycle_type_distribution.png"), dpi=120)
    plt.close()

    # 3. Oscillation distribution
    fig, ax = plt.subplots(figsize=(10, 6))
    sns.countplot(data=cycles, x="oscillation_count", hue="oscillation_count", palette="viridis", ax=ax, legend=False)
    ax.set_title("Oscillation Distribution per Cycle")
    ax.set_xlabel("Oscillations (O)")
    ax.set_ylabel("Frequency")
    fig.tight_layout()
    fig.savefig(os.path.join(PLOTS_DIR, "oscillation_distribution.png"), dpi=120)
    plt.close()

    # 4. Recovery vs Trend cycles (pie + bar)
    fig, axes = plt.subplots(1, 2, figsize=(12, 5))
    type_counts = cycles["cycle_type"].value_counts()
    axes[0].pie(type_counts, labels=type_counts.index, autopct="%1.1f%%", colors=["#66c2a5", "#fc8d62"])
    axes[0].set_title("Recovery vs Trend (Share)")
    sns.barplot(x=type_counts.index, y=type_counts.values, hue=type_counts.index, palette="Set2", ax=axes[1], legend=False)
    axes[1].set_title("Recovery vs Trend (Count)")
    axes[1].set_ylabel("Cycles")
    fig.tight_layout()
    fig.savefig(os.path.join(PLOTS_DIR, "recovery_vs_trend.png"), dpi=120)
    plt.close()

    # 5. D vs oscillation probability (binned)
    cycles["d_bin"] = pd.cut(cycles["d_distance_points"], bins=8)
    d_osc = cycles.groupby("d_bin", observed=True).agg(
        cycles=("cycle_id", "count"),
        avg_osc=("oscillation_count", "mean"),
        p_o_ge_3=("oscillation_count", lambda s: (s >= 3).mean()),
    ).reset_index()
    d_osc["d_mid"] = d_osc["d_bin"].apply(lambda x: x.mid)

    fig, ax1 = plt.subplots(figsize=(11, 6))
    ax1.bar(range(len(d_osc)), d_osc["cycles"], alpha=0.4, color="steelblue", label="Cycle count")
    ax1.set_ylabel("Cycle Count")
    ax1.set_xlabel("D Distance Bin (points)")
    ax1.set_xticks(range(len(d_osc)))
    ax1.set_xticklabels([f"{v:.0f}" for v in d_osc["d_mid"]], rotation=45, ha="right")

    ax2 = ax1.twinx()
    ax2.plot(range(len(d_osc)), d_osc["p_o_ge_3"], color="crimson", marker="o", linewidth=2, label="P(O≥3)")
    ax2.set_ylabel("P(O ≥ 3)")
    ax2.set_ylim(0, 1)
    ax1.set_title("D Distance vs Oscillation Probability")
    fig.tight_layout()
    fig.savefig(os.path.join(PLOTS_DIR, "d_vs_oscillation_probability.png"), dpi=120)
    plt.close()

    # 6. Large-movement frequency (from tick movement data)
    if "movement_pts" in movement.columns:
        mov = movement["movement_pts"].dropna()
        thresholds = [10, 25, 50, 100, 200, 500]
        freq = [(mov >= t).mean() for t in thresholds]
        fig, ax = plt.subplots(figsize=(10, 6))
        ax.bar([str(t) for t in thresholds], freq, color="#8da0cb")
        ax.set_title("Large Tick Movement Frequency")
        ax.set_xlabel("Movement Threshold (points)")
        ax.set_ylabel("Fraction of Ticks")
        for i, v in enumerate(freq):
            ax.text(i, v + 0.002, f"{v:.1%}", ha="center", fontsize=9)
        fig.tight_layout()
        fig.savefig(os.path.join(PLOTS_DIR, "large_movement_frequency.png"), dpi=120)
        plt.close()

    # 7. Cumulative PNL over time
    fig, ax = plt.subplots(figsize=(14, 6))
    ax.plot(cycles["end_time"], cycles["balance"], color="green", linewidth=1.5)
    ax.axhline(INITIAL_BALANCE, color="gray", linestyle="--", linewidth=0.8)
    ax.set_title("Cycle Results Over Time (Account Balance)")
    ax.set_xlabel("Time")
    ax.set_ylabel("Balance ($)")
    fig.tight_layout()
    fig.savefig(os.path.join(PLOTS_DIR, "cycle_results_over_time.png"), dpi=120)
    plt.close()

    # 8. Cumulative PNL by cycle id
    fig, ax = plt.subplots(figsize=(12, 6))
    ax.plot(cycles["cycle_id"], cycles["cumulative_pnl"], color="darkgreen", linewidth=1.2)
    ax.set_title("Cumulative Profit/Loss over Cycles")
    ax.set_xlabel("Cycle ID")
    ax.set_ylabel("Cumulative PNL ($)")
    fig.tight_layout()
    fig.savefig(os.path.join(PLOTS_DIR, "cumulative_pnl.png"), dpi=120)
    plt.close()

    # 9. D vs oscillations scatter
    fig, ax = plt.subplots(figsize=(10, 6))
    sns.scatterplot(data=cycles, x="d_distance_points", y="oscillation_count", hue="cycle_type", alpha=0.5, ax=ax)
    ax.set_title("Grid Spacing (D) vs Oscillations")
    ax.set_xlabel("D Distance (Points)")
    ax.set_ylabel("Oscillations")
    fig.tight_layout()
    fig.savefig(os.path.join(PLOTS_DIR, "d_vs_oscillations.png"), dpi=120)
    plt.close()

    print(f"Generated {len(os.listdir(PLOTS_DIR))} plots in {PLOTS_DIR}")
    print("\nKey metrics:")
    for _, row in summary.iterrows():
        print(f"  {row['metric']}: {row['value']} ({row['unit']})")


if __name__ == "__main__":
    main()
