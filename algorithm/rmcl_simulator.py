import math
from collections import deque
from datetime import datetime
from typing import Deque, Dict, List, Optional, Tuple

from rmcl_config import *


class OrderType:
    BUY_STOP = "BUY_STOP"
    SELL_STOP = "SELL_STOP"
    BUY = "BUY"
    SELL = "SELL"


class State:
    IDLE = "IDLE"
    WAITING = "WAITING"
    RECOVERY_B1_FILLED = "RECOVERY_B1_FILLED"
    RECOVERY_S1_FILLED = "RECOVERY_S1_FILLED"
    TREND_BUY = "TREND_BUY"
    TREND_SELL = "TREND_SELL"
    RECOVERY_ACTIVE = "RECOVERY_ACTIVE"
    CLOSING = "CLOSING"


class Order:
    def __init__(self, order_type: str, volume: float, price: float):
        self.type = order_type
        self.volume = volume
        self.price = price
        self.is_filled = False
        self.fill_price = 0.0

    def fill(self, price: float):
        self.is_filled = True
        # MT5 Strategy Tester fills stop orders at the order price when triggered.
        self.fill_price = self.price
        if self.type == OrderType.BUY_STOP:
            self.type = OrderType.BUY
        elif self.type == OrderType.SELL_STOP:
            self.type = OrderType.SELL


class Cycle:
    def __init__(self, cycle_id: int):
        self.cycle_id = cycle_id
        self.state = State.WAITING
        self.level_0 = 0.0
        self.d_distance = 0.0
        self.buy_levels: List[float] = []
        self.sell_levels: List[float] = []
        self.orders: List[Order] = []
        self.oscillation_count = 0
        self.recovery_direction = 0
        self.trend_direction = 0
        self.buy_count = 0
        self.sell_count = 0
        self.trailing_price = 0.0
        self.recovery_trailing_peak = 0.0
        self.expected_buy_count = 0
        self.expected_sell_count = 0
        self.basket_breakeven = 0.0
        self.profit_loss = 0.0
        self.start_time: Optional[datetime] = None
        self.end_time: Optional[datetime] = None
        self.max_drawdown = 0.0
        self.cycle_type = "TREND"


class RiskEngine:
    """Mirrors RML_RiskEngine.mqh — tick buffer + spread/noise/ATR/min D."""

    def __init__(self):
        self.tick_buffer: List[float] = [0.0] * TICK_SAMPLE_SIZE
        self.tick_count = 0
        self.m1_bars: Deque[Dict] = deque(maxlen=ATR_PERIOD + 2)
        self._current_m1: Optional[Dict] = None
        self.atr_value = 0.0

    def update_tick(self, bid: float, timestamp: datetime):
        if self.tick_count == 0:
            self.tick_buffer[0] = bid
            self.tick_count = 1
            self._update_m1_bar(bid, timestamp)
            return

        for i in range(TICK_SAMPLE_SIZE - 1, 0, -1):
            self.tick_buffer[i] = self.tick_buffer[i - 1]
        self.tick_buffer[0] = bid
        if self.tick_count < TICK_SAMPLE_SIZE:
            self.tick_count += 1

        self._update_m1_bar(bid, timestamp)
        self._update_atr()

    def _update_m1_bar(self, bid: float, timestamp: datetime):
        minute_key = timestamp.replace(second=0, microsecond=0)
        if self._current_m1 is None or self._current_m1["minute"] != minute_key:
            if self._current_m1 is not None:
                self.m1_bars.append(self._current_m1)
            self._current_m1 = {
                "minute": minute_key,
                "open": bid,
                "high": bid,
                "low": bid,
                "close": bid,
            }
        else:
            bar = self._current_m1
            bar["high"] = max(bar["high"], bid)
            bar["low"] = min(bar["low"], bid)
            bar["close"] = bid

    def _update_atr(self):
        bars = list(self.m1_bars)
        if len(bars) < 2:
            self.atr_value = 0.0
            return

        true_ranges = []
        for i in range(1, len(bars)):
            high = bars[i]["high"]
            low = bars[i]["low"]
            prev_close = bars[i - 1]["close"]
            tr = max(high - low, abs(high - prev_close), abs(low - prev_close))
            true_ranges.append(tr)

        if len(true_ranges) < ATR_PERIOD:
            self.atr_value = 0.0
            return

        atr = sum(true_ranges[:ATR_PERIOD]) / ATR_PERIOD
        for tr in true_ranges[ATR_PERIOD:]:
            atr = ((atr * (ATR_PERIOD - 1)) + tr) / ATR_PERIOD
        self.atr_value = atr

    def calculate_d(self, spread_points: float) -> float:
        d_spread = SPREAD_MULTIPLIER * spread_points * POINT_VALUE

        total_diff = 0.0
        valid_ticks = 0
        for i in range(self.tick_count - 1):
            if self.tick_buffer[i] > 0 and self.tick_buffer[i + 1] > 0:
                total_diff += abs(self.tick_buffer[i] - self.tick_buffer[i + 1])
                valid_ticks += 1

        d_noise = 0.0
        if valid_ticks > 0:
            avg_noise = total_diff / valid_ticks
            d_noise = NOISE_MULTIPLIER * avg_noise * math.sqrt(valid_ticks)

        d_volatility = ATR_MULTIPLIER * self.atr_value
        d_min = MIN_D * POINT_VALUE

        d = max(d_spread, d_noise, d_volatility, d_min)

        if d > MAX_D * POINT_VALUE:
            excess = d - (MAX_D * POINT_VALUE)
            d = (MAX_D * POINT_VALUE) + (excess * 0.5)
            min_safe_d = spread_points * 2.0 * POINT_VALUE
            d = max(d, min_safe_d)

        return d


class RMCLSimulator:
    def __init__(self):
        self.cycle_count = 0
        self.current_cycle: Optional[Cycle] = None
        self.completed_cycles: List[Cycle] = []
        self.balance = INITIAL_BALANCE
        self.risk_engine = RiskEngine()
        self._state = State.IDLE
        self._last_bid = 0.0
        self._last_ask = 0.0

    def _simulated_quotes(self, bid: float) -> Tuple[float, float, float]:
        spread_pts = SIMULATED_SPREAD_POINTS
        ask = bid + spread_pts * POINT_VALUE
        return bid, ask, spread_pts

    def _is_trading_allowed(self, timestamp: datetime, spread_points: float) -> bool:
        if spread_points > MAX_SPREAD:
            return False
        if not ENABLE_TIME_FILTER:
            return True
        hour = timestamp.hour
        start, end = TRADING_START_HOUR, TRADING_END_HOUR
        if start < end:
            return start <= hour < end
        return hour >= start or hour < end

    def _position_counts(self, cycle: Cycle) -> Tuple[int, int]:
        buy_count = 0
        sell_count = 0
        for order in cycle.orders:
            if not order.is_filled:
                continue
            units = int(order.volume / BASE_LOT)
            if order.type == OrderType.BUY:
                buy_count += units
            elif order.type == OrderType.SELL:
                sell_count += units
        return buy_count, sell_count

    def _update_basket_state(self, cycle: Cycle, spread_points: float):
        buy_count, sell_count = self._position_counts(cycle)
        cycle.buy_count = buy_count
        cycle.sell_count = sell_count

        total_buy_vol = sum(o.volume for o in cycle.orders if o.is_filled and o.type == OrderType.BUY)
        total_sell_vol = sum(o.volume for o in cycle.orders if o.is_filled and o.type == OrderType.SELL)
        weighted_buy = sum(o.fill_price * o.volume for o in cycle.orders if o.is_filled and o.type == OrderType.BUY)
        weighted_sell = sum(o.fill_price * o.volume for o in cycle.orders if o.is_filled and o.type == OrderType.SELL)

        total_vol = total_buy_vol + total_sell_vol
        if total_vol <= 0:
            cycle.basket_breakeven = 0.0
            return

        recovery_states = {
            State.RECOVERY_ACTIVE,
            State.RECOVERY_S1_FILLED,
            State.RECOVERY_B1_FILLED,
        }

        if cycle.state in recovery_states:
            if total_buy_vol != total_sell_vol:
                cycle.basket_breakeven = (weighted_buy - weighted_sell) / (total_buy_vol - total_sell_vol)
                spread_cost = spread_points * POINT_VALUE
                if total_buy_vol > total_sell_vol:
                    cycle.basket_breakeven += spread_cost
                else:
                    cycle.basket_breakeven -= spread_cost
            else:
                cycle.basket_breakeven = 0.0
        else:
            cycle.basket_breakeven = (weighted_buy + weighted_sell) / total_vol
            buffer = TREND_BE_BUFFER_POINTS * POINT_VALUE
            if cycle.trend_direction == 1:
                cycle.basket_breakeven += buffer
            elif cycle.trend_direction == -1:
                cycle.basket_breakeven -= buffer

    def _basket_pnl(self, cycle: Cycle, bid: float, ask: float) -> float:
        pnl = 0.0
        for order in cycle.orders:
            if not order.is_filled:
                continue
            if order.type == OrderType.BUY:
                pnl += (bid - order.fill_price) * order.volume * CONTRACT_SIZE
            elif order.type == OrderType.SELL:
                pnl += (order.fill_price - ask) * order.volume * CONTRACT_SIZE
        return pnl

    def start_new_cycle(self, timestamp: datetime, bid: float, spread_points: float):
        if not self._is_trading_allowed(timestamp, spread_points):
            return

        self.cycle_count += 1
        cycle = Cycle(self.cycle_count)
        cycle.start_time = timestamp
        cycle.d_distance = self.risk_engine.calculate_d(spread_points)
        cycle.level_0 = bid

        for i in range(LADDER_LEVELS):
            cycle.buy_levels.append(cycle.level_0 + (i + 1) * cycle.d_distance)
            cycle.sell_levels.append(cycle.level_0 - (i + 1) * cycle.d_distance)

        for i in range(INITIAL_LADDER_LEVELS):
            self.place_order(cycle, OrderType.BUY_STOP, BASE_LOT, cycle.buy_levels[i])
            self.place_order(cycle, OrderType.SELL_STOP, BASE_LOT, cycle.sell_levels[i])

        cycle.state = State.WAITING
        self.current_cycle = cycle
        self._state = State.WAITING

    def _order_margin(self, volume: float, price: float) -> float:
        return (volume * CONTRACT_SIZE * price) / LEVERAGE

    def _total_margin(self, cycle: Cycle) -> float:
        margin = 0.0
        for order in cycle.orders:
            if order.is_filled:
                margin += self._order_margin(order.volume, order.fill_price)
            else:
                margin += self._order_margin(order.volume, order.price)
        return margin

    def _free_margin(self, cycle: Cycle) -> float:
        equity = self.balance + self._basket_pnl(cycle, self._last_bid, self._last_ask)
        return equity - self._total_margin(cycle)

    def place_order(self, cycle: Cycle, order_type: str, volume: float, price: float) -> bool:
        if volume <= 0:
            return False

        price = round(price, PRICE_DIGITS)
        required = self._order_margin(volume, price)
        if required > self._free_margin(cycle):
            return False

        cycle.orders.append(Order(order_type, volume, price))
        return True

    def cancel_orders_above(self, cycle: Cycle, level: float):
        cycle.orders = [o for o in cycle.orders if o.is_filled or not (o.price > level + 0.0001)]

    def cancel_orders_below(self, cycle: Cycle, level: float):
        cycle.orders = [o for o in cycle.orders if o.is_filled or not (o.price < level - 0.0001)]

    def _fill_pending_orders(self, cycle: Cycle, bid: float, ask: float):
        for order in cycle.orders:
            if order.is_filled:
                continue
            if order.type == OrderType.BUY_STOP and ask >= order.price:
                order.fill(ask)
            elif order.type == OrderType.SELL_STOP and bid <= order.price:
                order.fill(bid)

    def _pending_counts(self, cycle: Cycle) -> Tuple[int, int]:
        pending_buys = sum(
            1 for o in cycle.orders if not o.is_filled and o.type == OrderType.BUY_STOP
        )
        pending_sells = sum(
            1 for o in cycle.orders if not o.is_filled and o.type == OrderType.SELL_STOP
        )
        return pending_buys, pending_sells

    def calculate_new_buys(self, sell_count: int, buy_count: int) -> int:
        return (sell_count * 2) - buy_count

    def calculate_new_sells(self, buy_count: int, sell_count: int) -> int:
        return (buy_count * 2) - sell_count

    def _process_scalping_exit(self, cycle: Cycle, bid: float, ask: float):
        if not SCALPING_MODE or cycle.state == State.CLOSING:
            return

        be = cycle.basket_breakeven
        if be <= 0:
            return

        net_direction = 0
        if cycle.buy_count > cycle.sell_count:
            net_direction = 1
        elif cycle.sell_count > cycle.buy_count:
            net_direction = -1

        target = SCALP_TARGET_POINTS * POINT_VALUE
        if net_direction == 1 and bid >= be + target:
            cycle.state = State.CLOSING
        elif net_direction == -1 and ask <= be - target:
            cycle.state = State.CLOSING

    def _process_trend(self, cycle: Cycle, bid: float, ask: float):
        if SCALPING_MODE:
            return

        be = cycle.basket_breakeven
        if be <= 0:
            return

        trailing_gap = cycle.d_distance * 0.5

        if cycle.state == State.TREND_BUY:
            target_sl = bid - trailing_gap
            if target_sl > cycle.trailing_price and target_sl >= be:
                cycle.trailing_price = target_sl
            if cycle.trailing_price > 0 and bid <= cycle.trailing_price:
                cycle.state = State.CLOSING

        elif cycle.state == State.TREND_SELL:
            target_sl = ask + trailing_gap
            if (cycle.trailing_price == 0 or target_sl < cycle.trailing_price) and target_sl <= be:
                cycle.trailing_price = target_sl
            if cycle.trailing_price > 0 and ask >= cycle.trailing_price:
                cycle.state = State.CLOSING

    def _process_recovery(self, cycle: Cycle, bid: float, ask: float, spread_points: float):
        if cycle.buy_count > 0 and cycle.sell_count > 0:
            net_direction = 1 if cycle.buy_count > cycle.sell_count else -1
            current_price = bid

            crossed_be = (
                (net_direction == 1 and current_price >= cycle.basket_breakeven)
                or (net_direction == -1 and current_price <= cycle.basket_breakeven)
                or cycle.recovery_trailing_peak != 0
            )

            if crossed_be:
                if cycle.recovery_trailing_peak == 0:
                    cycle.recovery_trailing_peak = current_price

                if net_direction == 1 and current_price > cycle.recovery_trailing_peak:
                    cycle.recovery_trailing_peak = current_price
                elif net_direction == -1 and current_price < cycle.recovery_trailing_peak:
                    cycle.recovery_trailing_peak = current_price

                trailing_distance = cycle.d_distance * 0.5
                floor_be = cycle.basket_breakeven
                if net_direction == 1 and current_price <= max(
                    cycle.recovery_trailing_peak - trailing_distance, floor_be
                ):
                    cycle.state = State.CLOSING
                    return
                if net_direction == -1 and current_price >= min(
                    cycle.recovery_trailing_peak + trailing_distance, floor_be
                ):
                    cycle.state = State.CLOSING
                    return

        if cycle.state != State.RECOVERY_ACTIVE:
            return

        if cycle.buy_count < cycle.expected_buy_count or cycle.sell_count < cycle.expected_sell_count:
            return

        if spread_points > (cycle.d_distance / POINT_VALUE) * 0.5:
            return

        pending_buys, pending_sells = self._pending_counts(cycle)
        if not (
            pending_buys == 0
            and pending_sells == 0
            and cycle.buy_count > 0
            and cycle.sell_count > 0
        ):
            return

        cycle.oscillation_count += 1

        if cycle.recovery_direction == -1:
            if cycle.sell_count > cycle.buy_count:
                new_buys = self.calculate_new_buys(cycle.sell_count, cycle.buy_count)
                cycle.expected_buy_count += new_buys
                self.place_order(cycle, OrderType.BUY_STOP, new_buys * BASE_LOT, cycle.level_0)
            else:
                new_sells = self.calculate_new_sells(cycle.buy_count, cycle.sell_count)
                cycle.expected_sell_count += new_sells
                self.place_order(
                    cycle, OrderType.SELL_STOP, new_sells * BASE_LOT, cycle.sell_levels[0]
                )

        elif cycle.recovery_direction == 1:
            if cycle.buy_count > cycle.sell_count:
                new_sells = self.calculate_new_sells(cycle.buy_count, cycle.sell_count)
                cycle.expected_sell_count += new_sells
                self.place_order(cycle, OrderType.SELL_STOP, new_sells * BASE_LOT, cycle.level_0)
            else:
                new_buys = self.calculate_new_buys(cycle.sell_count, cycle.buy_count)
                cycle.expected_buy_count += new_buys
                self.place_order(
                    cycle, OrderType.BUY_STOP, new_buys * BASE_LOT, cycle.buy_levels[0]
                )

    def process_tick(self, timestamp: datetime, raw_bid: float, raw_ask: float, raw_spread_points: float):
        bid, ask, spread_points = self._simulated_quotes(raw_bid)
        self._last_bid = bid
        self._last_ask = ask

        if self._state == State.IDLE:
            self.risk_engine.update_tick(bid, timestamp)
            if self._is_trading_allowed(timestamp, spread_points):
                self.start_new_cycle(timestamp, bid, spread_points)
            return

        cycle = self.current_cycle
        if cycle is None:
            return

        self.risk_engine.update_tick(bid, timestamp)
        self._fill_pending_orders(cycle, bid, ask)

        if cycle.state != State.IDLE:
            self._update_basket_state(cycle, spread_points)

            pending_buys, pending_sells = self._pending_counts(cycle)
            if cycle.buy_count == 0 and cycle.sell_count == 0 and pending_buys == 0 and pending_sells == 0:
                if cycle.state != State.CLOSING:
                    cycle.state = State.CLOSING

        pnl = self._basket_pnl(cycle, bid, ask)
        cycle.profit_loss = pnl
        if pnl < cycle.max_drawdown:
            cycle.max_drawdown = pnl

        self._process_scalping_exit(cycle, bid, ask)

        if cycle.state == State.WAITING:
            if cycle.buy_count >= 1 and (cycle.sell_count == 0 or bid >= cycle.level_0):
                cycle.state = State.RECOVERY_B1_FILLED
                cycle.recovery_direction = 1
                self.place_order(cycle, OrderType.SELL_STOP, 2 * BASE_LOT, cycle.level_0)
            elif cycle.sell_count >= 1:
                cycle.state = State.RECOVERY_S1_FILLED
                cycle.recovery_direction = -1
                self.place_order(cycle, OrderType.BUY_STOP, 2 * BASE_LOT, cycle.level_0)

        elif cycle.state == State.RECOVERY_S1_FILLED:
            if cycle.sell_count >= 2:
                self.cancel_orders_above(cycle, cycle.level_0 + 0.0001)
                cycle.state = State.TREND_SELL
                cycle.trend_direction = -1
                cycle.cycle_type = "TREND"
            elif cycle.buy_count >= 2:
                self.cancel_orders_above(cycle, cycle.level_0 + 0.0001)
                self.cancel_orders_below(cycle, cycle.sell_levels[0] - 0.0001)
                cycle.expected_buy_count = 2
                cycle.expected_sell_count = 1
                cycle.oscillation_count = 1
                cycle.state = State.RECOVERY_ACTIVE
                cycle.cycle_type = "RECOVERY"

        elif cycle.state == State.RECOVERY_B1_FILLED:
            if cycle.buy_count >= 2:
                self.cancel_orders_below(cycle, cycle.level_0 - 0.0001)
                cycle.state = State.TREND_BUY
                cycle.trend_direction = 1
                cycle.cycle_type = "TREND"
            elif cycle.sell_count >= 2:
                self.cancel_orders_below(cycle, cycle.level_0 - 0.0001)
                self.cancel_orders_above(cycle, cycle.buy_levels[0] + 0.0001)
                cycle.expected_buy_count = 1
                cycle.expected_sell_count = 2
                cycle.oscillation_count = 1
                cycle.state = State.RECOVERY_ACTIVE
                cycle.cycle_type = "RECOVERY"

        elif cycle.state == State.TREND_BUY:
            if cycle.sell_count >= 2:
                self.cancel_orders_below(cycle, cycle.level_0 - 0.0001)
                self.cancel_orders_above(cycle, cycle.buy_levels[1] + 0.0001)
                cycle.expected_buy_count = 2
                cycle.expected_sell_count = 2
                cycle.oscillation_count = 1
                cycle.state = State.RECOVERY_ACTIVE
                cycle.cycle_type = "RECOVERY"
            else:
                self._process_trend(cycle, bid, ask)

        elif cycle.state == State.TREND_SELL:
            if cycle.buy_count >= 2:
                self.cancel_orders_above(cycle, cycle.level_0 + 0.0001)
                self.cancel_orders_below(cycle, cycle.sell_levels[1] - 0.0001)
                cycle.expected_buy_count = 2
                cycle.expected_sell_count = 2
                cycle.oscillation_count = 1
                cycle.state = State.RECOVERY_ACTIVE
                cycle.cycle_type = "RECOVERY"
            else:
                self._process_trend(cycle, bid, ask)

        elif cycle.state == State.RECOVERY_ACTIVE:
            self._process_recovery(cycle, bid, ask, spread_points)

        if cycle.state == State.CLOSING:
            cycle.end_time = timestamp
            cycle.profit_loss = self._basket_pnl(cycle, bid, ask)
            self.completed_cycles.append(cycle)
            self.balance += cycle.profit_loss
            self.current_cycle = None
            self._state = State.IDLE
            return
