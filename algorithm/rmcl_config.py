import os

# ============================================================
# PROJECT PATHS
# ============================================================

RAW_DATA_FILE = "data/raw/xauusd-tick-2026-07-01-2026-07-14.csv"

# ============================================================
# SYMBOL / TIME SETTINGS  (matches MT5 XAUUSD 3-digit broker)
# ============================================================

SYMBOL = "XAUUSD"
POINT_VALUE = 0.001
PRICE_DIGITS = 3
CONTRACT_SIZE = 100  # oz per standard lot — used for PnL: diff * lots * CONTRACT_SIZE

# MT5 Strategy Tester uses a fixed ECN spread, not the inflated CSV spread (~700 pts).
SIMULATED_SPREAD_POINTS = 15.0

# ============================================================
# LADDER / D SETTINGS  (from RML_Settings.mqh inputs)
# ============================================================

MIN_D = 80.0
MAX_D = 180.0
SPREAD_MULTIPLIER = 10.0
NOISE_MULTIPLIER = 3.5
ATR_MULTIPLIER = 0.45
TICK_SAMPLE_SIZE = 300
ATR_PERIOD = 14
MAX_SPREAD = 25.0

LADDER_LEVELS = 10
INITIAL_LADDER_LEVELS = 5

# ============================================================
# LOT SIZING
# ============================================================

BASE_LOT = 0.01
MAGIC_NUMBER = 123456
INITIAL_BALANCE = 10000.0
# MT5 Strategy Tester default for XAUUSD
LEVERAGE = 100

# ============================================================
# MARKET / EXECUTION
# ============================================================

SCALPING_MODE = True
# InpScalpTargetPips=5 → 5 pips × 10 points/pip = 50 points
SCALP_TARGET_POINTS = 50.0

MAX_OSCILLATION = 4
TRAILING_STEP_POINTS = 10.0
TREND_BE_BUFFER_POINTS = 20.0  # hardcoded in UpdateBasketState for trend states

# ============================================================
# TIME FILTERS  (broker/server time — matches EA defaults)
# ============================================================

ENABLE_TIME_FILTER = True
TRADING_START_HOUR = 1
TRADING_END_HOUR = 20
