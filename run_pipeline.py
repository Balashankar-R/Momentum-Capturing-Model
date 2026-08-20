"""
Run the full RMCL pipeline end-to-end.
"""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent

STEPS = [
    ("PySpark: prepare ticks", [sys.executable, "pyspark/01_prepare_ticks.py"], ROOT),
    ("PySpark: movement analysis", [sys.executable, "pyspark/02_movement_analysis.py"], ROOT),
    ("RMCL backtest", [sys.executable, "algorithm/run_rmcl_backtest.py"], ROOT),
    ("Benchmark validation", [sys.executable, "algorithm/validate_benchmark.py"], ROOT),
    ("Matplotlib analysis", [sys.executable, "analysis/rmcl_analysis.py"], ROOT),
    ("SQL export + PostgreSQL load", [sys.executable, "sql/load_to_postgres.py"], ROOT),
]


def main():
    for label, cmd, cwd in STEPS:
        print(f"\n{'=' * 60}\n{label}\n{'=' * 60}")
        result = subprocess.run(cmd, cwd=cwd)
        if result.returncode != 0:
            print(f"FAILED: {label}")
            sys.exit(result.returncode)
    print("\nPipeline complete.")


if __name__ == "__main__":
    main()
