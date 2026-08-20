import os

import pandas as pd

from rmcl_config import INITIAL_BALANCE

project_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bench = pd.read_csv(
    os.path.join(project_root, "Benchmark it should meet/testergraph.report.2026.08.09.csv"),
    sep="\t",
    encoding="utf-16",
)
cycles = pd.read_csv(os.path.join(project_root, "data/output/cycle_results.csv"))

print("=== SUMMARY ===")
bench_final = bench.iloc[-1]["<BALANCE>"]
py_final = INITIAL_BALANCE + cycles["profit_loss"].sum()
print(f"Benchmark final balance: {bench_final:.2f}")
print(f"Python final balance:    {py_final:.2f}")
print(f"Benchmark profit:        {bench_final - INITIAL_BALANCE:.2f}")
print(f"Python profit:           {cycles['profit_loss'].sum():.2f}")
print(f"Delta:                   {py_final - bench_final:.2f}")
print(f"Python cycles:           {len(cycles)}")
print(f"Avg profit/cycle:        {cycles['profit_loss'].mean():.4f}")
print(f"D points range:          {cycles['d_distance_points'].min():.1f} - {cycles['d_distance_points'].max():.1f}")
print(f"Cycle types:             {cycles['cycle_type'].value_counts().to_dict()}")

cycles["end_time"] = pd.to_datetime(cycles["end_time"])
cycles["start_time"] = pd.to_datetime(cycles["start_time"])
cycles = cycles.sort_values("end_time")
cycles["balance"] = INITIAL_BALANCE + cycles["profit_loss"].cumsum()

bench["dt"] = pd.to_datetime(bench["<DATE>"], format="%Y.%m.%d %H:%M")
bench_min = bench.groupby("dt")["<BALANCE>"].last().reset_index()

# Compare end-of-day balances
for day in pd.date_range("2026-07-01", "2026-07-14"):
    d = day.date()
    py_day = cycles[cycles["end_time"].dt.date == d]
    bench_day = bench_min[bench_min["dt"].dt.date == d]
    if py_day.empty or bench_day.empty:
        continue
    py_bal = py_day["balance"].iloc[-1]
    bench_bal = bench_day["<BALANCE>"].iloc[-1]
    print(f"{d}: Python={py_bal:.2f}  Bench={bench_bal:.2f}  diff={py_bal - bench_bal:+.2f}  cycles={len(py_day)}")

print(f"\nFirst python cycle: {cycles.iloc[0]['start_time']} pnl={cycles.iloc[0]['profit_loss']}")
print(f"First bench change: {bench.iloc[1]['<DATE>']} bal={bench.iloc[1]['<BALANCE>']}")
