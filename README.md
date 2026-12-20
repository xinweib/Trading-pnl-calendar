<div align="center">

<img src="assets/logo.png" alt="PnL Calendar logo" width="180">

# PnL Calendar for MetaTrader 5

![Version](https://img.shields.io/badge/Version-2.1-blue)
![Platform](https://img.shields.io/badge/Platform-MetaTrader%205-blue)
![Language](https://img.shields.io/badge/Language-MQL5%20(100%25%20Native)-brightgreen)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![MQL5 Market](https://img.shields.io/badge/MQL5%20Market-Free%20download-orange)](https://www.mql5.com/en/market/product/218242)

</div>

A trading dashboard that runs inside MetaTrader 5. Attach it to any chart to see your closed trades as a monthly P&L calendar. Above the calendar is a row of stats cards, and down the right side are weekly totals. You can show results in your account currency or in R multiples. Click any day to see every trade from that day, including its comment.

It reads your account history only. **It never opens, modifies or closes trades.**

![Dashboard in light mode](examples/dashboard-light.png)

## Features

- **Monthly calendar.** Each day shows its net P&L, number of trades and win rate. Green days are up, red days are down. Today is outlined.
- **Weekly totals.** A column on the right shows each week's P&L and how many days you traded.
- **Stats cards** for the month on screen:
  - **Net P&L**, with trade count, gross profit and fees
  - **Trade win %**, with a wins / breakeven / losses gauge and expectancy
  - **Profit factor**, with a donut chart and average R per trade
  - **Day win %**, with a green / flat / red days gauge
  - **Avg win / avg loss**, with comparison bars
- **$ / R toggle.** Switch the whole dashboard between account currency and R multiples.
- **Day details.** Click a day to see:
  - its total, win rate, best, worst and average trade
  - a P&L breakdown by symbol
  - a trade list with time, symbol, side, lots, profit, R and comment, sortable by any column
- **Trade details.** Click a trade in the list to see its ticket, magic number, open and close times and prices, stop loss, 1R value, gross and fees, and the full comment.
- **Strategy ranking.** One click ranks every strategy by its result, so you can see at a glance which EA is making money:
  - groups trades by magic number + comment, by magic number only, or by comment only
  - covers the month on screen or your whole history
  - shows trades, win %, profit factor, average trade and net result, with medals for the top three
  - click a strategy to see all of its trades, the same way as a day
- **Minimise to one week.** Collapse the dashboard into a slim strip at the top or bottom of the chart that shows a single week, with the candles visible again underneath. Step through weeks, click a day for its details, and expand back with one click.
- **Six colour themes**: Light, Dark, Midnight, Forest, Paper and Terminal, picked from a menu with a preview of each.
- **Live updates.** When a trade closes, the dashboard redraws.
- **Filters.** Limit the dashboard to one magic number or one symbol, for example to track a single EA.

| Dark mode | R-multiple view |
|---|---|
| ![Dark mode](examples/dashboard-dark.png) | ![R-multiple view](examples/r-multiple-view.png) |

![Day details with trade comments](examples/day-details.png)

| Strategy ranking | A strategy's trades |
|---|---|
| ![Strategy ranking](examples/strategy-ranking.png) | ![A strategy's trades](examples/strategy-trades.png) |

![Theme menu](examples/theme-menu.png)

![Minimised one-week strip at the bottom of the chart](examples/minimized-strip.png)

## Installation

**Easiest:** install it for free from the [MQL5 Market](https://www.mql5.com/en/market/product/218242). It appears under **Navigator → Expert Advisors → Market**.

**From source:**

1. Download `PnL Calendar.mq5`. A compiled `PnL Calendar.ex5` is also provided.
2. In MetaTrader 5, open **File → Open Data Folder** and copy the file into `MQL5/Experts/`.
3. If you copied the `.mq5`, open it in MetaEditor and press **Compile** (F7).
4. Back in MetaTrader, refresh the **Navigator** panel, then drag **PnL Calendar** onto a chart.

Use a chart you don't need for trading. By default the dashboard hides the candles and fills the whole chart. Removing the EA restores the chart. It doesn't need algo trading enabled because it never sends orders.

## Controls

| Action | How |
|---|---|
| Previous / next month | `‹` `›` buttons, or the ← → keys |
| Minimise / expand the dashboard | the button at the far right of the header |
| Previous / next week (minimised) | `‹` `›` buttons, or the ← → keys; **This week** jumps back |
| Jump back to the current month | **This month** |
| Switch between $ and R | the **$ \| R** toggle |
| Change colour theme | the theme button (half-filled circle), then pick a theme from the menu |
| Open the strategy ranking | the podium button |
| Change the ranking period or grouping | the switches above the ranking (month / all time, magic + comment / magic / comment) |
| Sort the ranking | click a column header; click again to reverse |
| See a strategy's trades | click it in the ranking; `‹` `›` or ← → step through strategies, **Ranking** or Esc goes back |
| Open a day | click a day that has trades |
| Previous / next trading day (in day details) | `‹` `›` buttons, or the ← → keys |
| Sort the trade list | click a column header (Time, Symbol, Type, Lots, Profit, R, Comment); click again to reverse |
| Scroll the trade list | mouse wheel, ↑ ↓ keys, or click the scrollbar |
| Show a trade's full details | click the trade |
| Close day details | `×`, Esc, or click outside the panel |

Your $ / R, theme, minimised state, sort and ranking choices are remembered for each chart, including when you change timeframe.

## Inputs

| Input | Default | Description |
|---|---|---|
| Magic number filter (-1 = all) | `-1` | Only count trades with this magic number. `-1` counts all trades. |
| Symbol filter (empty = all) | *(empty)* | Only count trades on this symbol. Leave empty for all symbols. |
| Shift day boundary vs server time (hours) | `0` | Hours added to server time before a trade is assigned to a day. Use this to make days start at your local midnight. |
| How 1R is measured | Initial stop loss | **Initial stop loss**: 1R is the money the trade would have lost at its original SL. **Fixed amount**: 1R is the amount set in the next input. |
| 1R in account currency | `0` | 1R in account currency. In *Fixed amount* mode it applies to every trade. In *Initial stop loss* mode it is the fallback for trades opened without an SL. `0` means no fallback. |
| Start in R mode (toggle on the dashboard) | `false` | Open the dashboard in R instead of currency. |
| Colour theme (change it on the dashboard) | Light | Theme to start with: Light, Dark, Midnight, Forest, Paper or Terminal. |
| Start minimised (toggle on the dashboard) | `false` | Open the dashboard as the one-week strip. |
| Minimised strip position | Top of the chart | Put the one-week strip at the top or the bottom of the chart. |
| Show stats cards (when there is room) | `true` | Show the stats row. It is hidden automatically when the chart window is too short. |
| Show weekly total column | `true` | Show weekly totals on the right. |
| Week starts on Monday | `false` | Use Monday first weeks instead of Sunday first. |
| Extra UI scale | `1.0` | Make everything larger or smaller. |
| Hide candles behind the dashboard | `true` | Hide the candles behind the full dashboard. They always show when the dashboard is minimised. |
| InpFont | `Segoe UI` | Font used for all text. |

## How the numbers are calculated

- **One trade = one closing deal.** If you close a position in three parts, it counts as three trades. Each trade is assigned to the day it closed.
- **Profit** is net: profit + swap + commission + fees. The opening commission is shared across partial closes by volume. The *Gross* and *Fees* figures on the Net P&L card are shown separately.
- **Deposits, withdrawals and other balance operations** are ignored.
- **Days** follow broker server time, adjusted by the day boundary shift input.
- **R multiple** = net profit ÷ 1R.
  - 1R comes from the stop loss when the trade was opened: first the opening deal, then the opening order.
  - If you moved the SL afterwards, the original value is still used.
  - Trades without an initial SL show "—" in R mode, unless *1R in account currency* is set. They are counted as "w/o SL" in the summaries.
- **Win / loss.** A trade or day is a win if its net profit is above zero and a loss if it is below. Exactly zero counts as breakeven.
- **Day colours and Day win %** follow the unit on screen: the money result in $ mode, the R result in R mode. In R mode a day can therefore change colour, for example when its trades without an SL made money but the ones with an SL lost. A day whose trades all lack an SL shows "—" on a grey card and counts as flat.
- **Strategies** are grouped by the comment of the *opening* deal, so exit notes such as `[sl 1.2345]` or `[tp …]` don't split one EA into many rows. Trades with no comment are grouped as "(no comment)", and magic number 0 is shown as "Manual".
- **Weekly totals** cover the full calendar row, including days from the next or previous month at the start or end of the calendar.

## Requirements and notes

- MetaTrader 5. Netting and hedging accounts are both supported.
- The dashboard is drawn on a canvas sized to the chart window, so it redraws when you resize the window.
- It reads your full account history each time it updates. On accounts with a very large history, the first draw may take a moment.
- In the Strategy Tester it only shows trades from the current test.
- Text sizing follows your Windows display scaling. If anything looks cramped or oversized, change *Extra UI scale*.

## Changelog

### 2.1
- **Minimise to one week**: collapse the dashboard into a one-week strip at the top or bottom of the chart, with the candles visible underneath.
- **Six colour themes**: Light, Dark, Midnight, Forest, Paper and Terminal, picked from a menu.
- **Strategy ranking**: rank results by magic number and/or comment, for the month or all time.
- **Sortable trade lists**: sort day and strategy trades by any column.
- **Fix**: in R mode, day colours and Day win % now follow the R result instead of the money result.

### 2.0
- Redesigned on a canvas with rounded cards, stats gauges and a profit-factor donut.
- **$ / R toggle** to show everything in account currency or R multiples.

## License

Released under the [MIT License](LICENSE).
