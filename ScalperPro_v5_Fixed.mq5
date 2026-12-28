//+------------------------------------------------------------------+
//|                                      ScalperPro_v5_Fixed.mq5     |
//|                         Ultra-Fast Scalper v5.01 (Fixed)         |
//|                                                                  |
//|  Fixes vs v5.00:                                                 |
//|   1. ArraySetAsSeries(..., true) on every indicator buffer       |
//|   2. RefreshIndicators() runs at the start of OnTick()           |
//|   3. ApplyTrailingStop() uses PositionSelectByTicket(ticket)     |
//|   4. M1 pinbar math guards against range1 == 0                   |
//+------------------------------------------------------------------+
#property copyright "ScalperPro"
#property link      ""
#property version   "5.01"
#property description "Ultra-Fast Scalper v5.01 (Fixed)"
#property description "M1 scalper with spread filter, pinbar confirmation, fast break-even,"
#property description "dual-buffer trailing stop, momentum exit, time stop, and equity kill switch."

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>

//--- trailing mode
enum ENUM_TRAIL_TYPE
  {
   TRAIL_ATR   = 0, // ATR buffer only
   TRAIL_STEP  = 1, // Fixed step buffer only
   TRAIL_DUAL  = 2  // Dual-buffer: tighter of ATR and step
  };

//--- inputs
input group "=== Risk & Execution ==="
input double RiskPercent        = 0.5;       // Risk percent of equity per trade
input int    MaxOpenPositions   = 1;         // Maximum open positions for this EA
input ulong  MagicNumber        = 99887766;  // Magic number
input int    SlippagePoints     = 10;        // Maximum slippage in points
input int    MaxSpreadPoints    = 25;        // Max spread in points (standard accounts)
input double SpreadAvgMult      = 1.8;       // Skip entry if spread > average * this
input int    SpreadAvgPeriod    = 50;        // Ticks used for average spread

input group "=== Stops & Targets ==="
input double SL_ATRMult         = 1.2;       // Stop-loss ATR multiplier
input double TP_ATRMult         = 1.6;       // Take-profit ATR multiplier
input int    MinStopPoints      = 30;        // Minimum SL/TP distance in points

input group "=== Fast Break-Even ==="
input bool   UseBreakEvenFast   = true;      // Enable fast break-even
input double BE_Trigger_R       = 0.5;       // Break-even trigger in R (risk units)
input int    BE_OffsetPoints    = 2;         // Lock this many points beyond entry

input group "=== Dual-Buffer Trailing Stop ==="
input ENUM_TRAIL_TYPE TrailType = TRAIL_DUAL; // Trailing mode
input double TrailATRMult       = 0.8;       // ATR trailing multiplier
input int    TrailStepPoints    = 5;         // Trailing step in points

input group "=== Exits & Protection ==="
input bool   CloseOnMomentumLoss = true;     // Close when momentum reverses
input int    MaxHoldSeconds      = 300;      // Time stop in seconds
input double MaxDrawdownPercent  = 15.0;     // Equity kill switch (% from peak)

input group "=== Indicator Periods (M1) ==="
input int    ATRPeriod          = 14;        // ATR period
input int    RSIPeriod          = 7;         // RSI period
input int    MACDFast           = 8;         // MACD fast EMA
input int    MACDSlow           = 17;        // MACD slow EMA
input int    MACDSignal         = 9;         // MACD signal SMA
input int    BBPeriod           = 20;        // Bollinger Bands period
input double BBDeviation        = 2.0;       // Bollinger Bands deviation
input double PinbarWickRatio    = 0.60;      // Minimum rejection wick / range
input double RSIBuyMax          = 45.0;      // Buy only if RSI is at or below this
input double RSISellMin         = 55.0;      // Sell only if RSI is at or above this

//--- trade objects
CTrade         trade;
CPositionInfo  posinfo;
COrderInfo     ordinfo;

//--- indicator handles
int h_atr_m1  = INVALID_HANDLE;
int h_rsi_m1  = INVALID_HANDLE;
int h_macd_m1 = INVALID_HANDLE;
int h_bb_m1   = INVALID_HANDLE;

//--- indicator buffers (series: index 0 = current bar)
double buf_atr_m1[];
double buf_rsi_m1[];
double buf_macd_main[];
double buf_macd_sig[];
double buf_bb_upper[];
double buf_bb_lower[];

const int BUFFER_BARS = 5;

//--- runtime state
double   g_peak_equity     = 0.0;
bool     g_kill_switch     = false;
double   g_spread_sum      = 0.0;
int      g_spread_samples  = 0;
datetime g_last_bar_time   = 0;

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(RiskPercent <= 0.0 || MaxOpenPositions < 1 || MaxSpreadPoints < 1)
     {
      Print("Invalid risk or execution inputs.");
      return(INIT_PARAMETERS_INCORRECT);
     }

   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(SlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetAsyncMode(false);

   h_atr_m1  = iATR(_Symbol, PERIOD_M1, ATRPeriod);
   h_rsi_m1  = iRSI(_Symbol, PERIOD_M1, RSIPeriod, PRICE_CLOSE);
   h_macd_m1 = iMACD(_Symbol, PERIOD_M1, MACDFast, MACDSlow, MACDSignal, PRICE_CLOSE);
   h_bb_m1   = iBands(_Symbol, PERIOD_M1, BBPeriod, 0, BBDeviation, PRICE_CLOSE);

   if(h_atr_m1 == INVALID_HANDLE || h_rsi_m1 == INVALID_HANDLE ||
      h_macd_m1 == INVALID_HANDLE || h_bb_m1 == INVALID_HANDLE)
     {
      Print("Failed to create indicator handles. Error ", GetLastError());
      return(INIT_FAILED);
     }

   // Fix 1: series indexing so buffer[0] is the newest bar
   ArraySetAsSeries(buf_atr_m1, true);
   ArraySetAsSeries(buf_rsi_m1, true);
   ArraySetAsSeries(buf_macd_main, true);
   ArraySetAsSeries(buf_macd_sig, true);
   ArraySetAsSeries(buf_bb_upper, true);
   ArraySetAsSeries(buf_bb_lower, true);

   g_peak_equity    = AccountInfoDouble(ACCOUNT_EQUITY);
   g_kill_switch    = false;
   g_spread_sum     = 0.0;
   g_spread_samples = 0;
   g_last_bar_time  = 0;

   Print("Ultra-Fast Scalper v5.01 (Fixed) initialized on ", _Symbol);
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(h_atr_m1  != INVALID_HANDLE) IndicatorRelease(h_atr_m1);
   if(h_rsi_m1  != INVALID_HANDLE) IndicatorRelease(h_rsi_m1);
   if(h_macd_m1 != INVALID_HANDLE) IndicatorRelease(h_macd_m1);
   if(h_bb_m1   != INVALID_HANDLE) IndicatorRelease(h_bb_m1);
  }

//+------------------------------------------------------------------+
//| Copy indicator values and keep series indexing                   |
//+------------------------------------------------------------------+
bool RefreshIndicators()
  {
   // Re-apply series flags in case CopyBuffer resized the arrays
   ArraySetAsSeries(buf_atr_m1, true);
   ArraySetAsSeries(buf_rsi_m1, true);
   ArraySetAsSeries(buf_macd_main, true);
   ArraySetAsSeries(buf_macd_sig, true);
   ArraySetAsSeries(buf_bb_upper, true);
   ArraySetAsSeries(buf_bb_lower, true);

   if(CopyBuffer(h_atr_m1,  0, 0, BUFFER_BARS, buf_atr_m1)    < BUFFER_BARS) return(false);
   if(CopyBuffer(h_rsi_m1,  0, 0, BUFFER_BARS, buf_rsi_m1)    < BUFFER_BARS) return(false);
   if(CopyBuffer(h_macd_m1, 0, 0, BUFFER_BARS, buf_macd_main) < BUFFER_BARS) return(false);
   if(CopyBuffer(h_macd_m1, 1, 0, BUFFER_BARS, buf_macd_sig)  < BUFFER_BARS) return(false);
   if(CopyBuffer(h_bb_m1,   1, 0, BUFFER_BARS, buf_bb_upper)  < BUFFER_BARS) return(false);
   if(CopyBuffer(h_bb_m1,   2, 0, BUFFER_BARS, buf_bb_lower)  < BUFFER_BARS) return(false);

   ArraySetAsSeries(buf_atr_m1, true);
   ArraySetAsSeries(buf_rsi_m1, true);
   ArraySetAsSeries(buf_macd_main, true);
   ArraySetAsSeries(buf_macd_sig, true);
   ArraySetAsSeries(buf_bb_upper, true);
   ArraySetAsSeries(buf_bb_lower, true);

   if(buf_atr_m1[0] <= 0.0)
      return(false);

   return(true);
  }

//+------------------------------------------------------------------+
//| Expert tick                                                      |
//+------------------------------------------------------------------+
void OnTick()
  {
   // Fix 2: populate buffers before any position or signal logic
   if(!RefreshIndicators())
      return;

   UpdateSpreadAverage();

   if(CheckEquityKillSwitch())
      return;

   ManagePositions();

   if(g_kill_switch)
      return;

   if(!IsNewM1Bar())
      return;

   if(CountOurPositions() >= MaxOpenPositions)
      return;

   if(!SpreadAllowsEntry())
      return;

   int signal = GetEntrySignal();
   if(signal > 0)
      OpenBuy();
   else if(signal < 0)
      OpenSell();
  }

//+------------------------------------------------------------------+
//| Manage open positions: time stop, momentum, BE, trailing         |
//+------------------------------------------------------------------+
void ManagePositions()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!posinfo.SelectByIndex(i))
         continue;
      if(posinfo.Symbol() != _Symbol || (ulong)posinfo.Magic() != MagicNumber)
         continue;

      ulong ticket = posinfo.Ticket();

      if(MaxHoldSeconds > 0)
        {
         datetime opened = (datetime)posinfo.Time();
         if((TimeCurrent() - opened) >= MaxHoldSeconds)
           {
            trade.PositionClose(ticket);
            continue;
           }
        }

      if(CloseOnMomentumLoss && MomentumReversed(posinfo.PositionType()))
        {
         trade.PositionClose(ticket);
         continue;
        }

      if(UseBreakEvenFast)
         ApplyBreakEven(ticket);

      ApplyTrailingStop(ticket);
     }
  }

//+------------------------------------------------------------------+
//| Fast break-even                                                  |
//+------------------------------------------------------------------+
void ApplyBreakEven(const ulong ticket)
  {
   if(!PositionSelectByTicket(ticket))
      return;

   ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   double open_price = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl         = PositionGetDouble(POSITION_SL);
   double tp         = PositionGetDouble(POSITION_TP);
   double bid        = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask        = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double point      = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits     = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   double risk = 0.0;
   if(type == POSITION_TYPE_BUY)
      risk = (sl > 0.0) ? (open_price - sl) : (SL_ATRMult * buf_atr_m1[0]);
   else
      risk = (sl > 0.0) ? (sl - open_price) : (SL_ATRMult * buf_atr_m1[0]);

   if(risk <= 0.0)
      return;

   double trigger = BE_Trigger_R * risk;
   double offset  = BE_OffsetPoints * point;

   if(type == POSITION_TYPE_BUY)
     {
      if((bid - open_price) < trigger)
         return;
      double new_sl = NormalizeDouble(open_price + offset, digits);
      if(sl >= new_sl && sl > 0.0)
         return;
      if(!StopsAreValid(new_sl, bid, true))
         return;
      trade.PositionModify(ticket, new_sl, tp);
     }
   else
     {
      if((open_price - ask) < trigger)
         return;
      double new_sl = NormalizeDouble(open_price - offset, digits);
      if(sl > 0.0 && sl <= new_sl)
         return;
      if(!StopsAreValid(new_sl, ask, false))
         return;
      trade.PositionModify(ticket, new_sl, tp);
     }
  }

//+------------------------------------------------------------------+
//| Dual-buffer trailing stop                                        |
//+------------------------------------------------------------------+
void ApplyTrailingStop(const ulong ticket)
  {
   // Fix 3: select by ticket, not by symbol
   if(!PositionSelectByTicket(ticket))
      return;

   if(PositionGetString(POSITION_SYMBOL) != _Symbol)
      return;
   if((ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
      return;

   ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   double open_price = PositionGetDouble(POSITION_PRICE_OPEN);
   double sl         = PositionGetDouble(POSITION_SL);
   double tp         = PositionGetDouble(POSITION_TP);
   double bid        = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask        = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double point      = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    digits     = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double atr        = buf_atr_m1[0];
   double step       = TrailStepPoints * point;

   if(atr <= 0.0 || point <= 0.0)
      return;

   double atr_dist  = TrailATRMult * atr;
   double step_dist = MathMax(step, MinStopDistance());

   double trail_dist = atr_dist;
   if(TrailType == TRAIL_STEP)
      trail_dist = step_dist;
   else if(TrailType == TRAIL_DUAL)
      trail_dist = MathMin(atr_dist, MathMax(step_dist, TrailStepPoints * point * 2.0));

   if(trail_dist < MinStopDistance())
      trail_dist = MinStopDistance();

   if(type == POSITION_TYPE_BUY)
     {
      if(bid <= open_price)
         return;
      double candidate = NormalizeDouble(bid - trail_dist, digits);
      if(sl > 0.0 && (candidate - sl) < step)
         return;
      if(candidate <= sl && sl > 0.0)
         return;
      if(candidate <= open_price && sl > 0.0 && sl >= open_price)
         candidate = sl;
      if(!StopsAreValid(candidate, bid, true))
         return;
      trade.PositionModify(ticket, candidate, tp);
     }
   else
     {
      if(ask >= open_price)
         return;
      double candidate = NormalizeDouble(ask + trail_dist, digits);
      if(sl > 0.0 && (sl - candidate) < step)
         return;
      if(sl > 0.0 && candidate >= sl)
         return;
      if(!StopsAreValid(candidate, ask, false))
         return;
      trade.PositionModify(ticket, candidate, tp);
     }
  }

//+------------------------------------------------------------------+
//| Momentum reversal against the open position                      |
//+------------------------------------------------------------------+
bool MomentumReversed(const ENUM_POSITION_TYPE type)
  {
   double macd_now  = buf_macd_main[0] - buf_macd_sig[0];
   double macd_prev = buf_macd_main[1] - buf_macd_sig[1];
   double rsi_now   = buf_rsi_m1[0];

   if(type == POSITION_TYPE_BUY)
      return(macd_now < 0.0 && macd_prev >= 0.0 && rsi_now < 50.0);

   return(macd_now > 0.0 && macd_prev <= 0.0 && rsi_now > 50.0);
  }

//+------------------------------------------------------------------+
//| Entry signal: BB touch + RSI + MACD + M1 pinbar                  |
//+------------------------------------------------------------------+
int GetEntrySignal()
  {
   double close1 = iClose(_Symbol, PERIOD_M1, 1);
   double rsi1   = buf_rsi_m1[1];
   double macd1  = buf_macd_main[1] - buf_macd_sig[1];
   double macd2  = buf_macd_main[2] - buf_macd_sig[2];

   bool bull_pin = IsBullishPinbarM1();
   bool bear_pin = IsBearishPinbarM1();

   bool buy_bb   = (close1 <= buf_bb_lower[1]);
   bool sell_bb  = (close1 >= buf_bb_upper[1]);
   bool buy_rsi  = (rsi1 <= RSIBuyMax);
   bool sell_rsi = (rsi1 >= RSISellMin);
   bool buy_macd = (macd1 > macd2);
   bool sell_macd= (macd1 < macd2);

   if(buy_bb && buy_rsi && buy_macd && bull_pin)
      return(1);
   if(sell_bb && sell_rsi && sell_macd && bear_pin)
      return(-1);

   return(0);
  }

//+------------------------------------------------------------------+
//| M1 bullish pinbar with divide-by-zero protection                 |
//+------------------------------------------------------------------+
bool IsBullishPinbarM1()
  {
   double high1  = iHigh(_Symbol, PERIOD_M1, 1);
   double low1   = iLow(_Symbol, PERIOD_M1, 1);
   double open1  = iOpen(_Symbol, PERIOD_M1, 1);
   double close1 = iClose(_Symbol, PERIOD_M1, 1);
   double range1 = high1 - low1;

   // Fix 4: skip the candle when high == low
   if(range1 > 0.0)
     {
      double body       = MathAbs(close1 - open1);
      double lower_wick = MathMin(open1, close1) - low1;
      double upper_wick = high1 - MathMax(open1, close1);
      if((lower_wick / range1) >= PinbarWickRatio &&
         (body / range1) <= 0.35 &&
         (upper_wick / range1) <= 0.25)
         return(true);
     }
   return(false);
  }

//+------------------------------------------------------------------+
//| M1 bearish pinbar with divide-by-zero protection                 |
//+------------------------------------------------------------------+
bool IsBearishPinbarM1()
  {
   double high1  = iHigh(_Symbol, PERIOD_M1, 1);
   double low1   = iLow(_Symbol, PERIOD_M1, 1);
   double open1  = iOpen(_Symbol, PERIOD_M1, 1);
   double close1 = iClose(_Symbol, PERIOD_M1, 1);
   double range1 = high1 - low1;

   if(range1 > 0.0)
     {
      double body       = MathAbs(close1 - open1);
      double lower_wick = MathMin(open1, close1) - low1;
      double upper_wick = high1 - MathMax(open1, close1);
      if((upper_wick / range1) >= PinbarWickRatio &&
         (body / range1) <= 0.35 &&
         (lower_wick / range1) <= 0.25)
         return(true);
     }
   return(false);
  }

//+------------------------------------------------------------------+
//| Open a buy                                                       |
//+------------------------------------------------------------------+
void OpenBuy()
  {
   double ask    = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double atr    = buf_atr_m1[0];
   double sl_dist = StopDistance(atr, SL_ATRMult);
   double tp_dist = StopDistance(atr, TP_ATRMult);
   int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   double sl = NormalizeDouble(ask - sl_dist, digits);
   double tp = NormalizeDouble(ask + tp_dist, digits);
   double lots = CalcLots(sl_dist);
   if(lots <= 0.0)
      return;

   if(!trade.Buy(lots, _Symbol, ask, sl, tp, "ScalperPro v5.01 Buy"))
      Print("Buy failed. Retcode=", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
  }

//+------------------------------------------------------------------+
//| Open a sell                                                      |
//+------------------------------------------------------------------+
void OpenSell()
  {
   double bid    = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double atr    = buf_atr_m1[0];
   double sl_dist = StopDistance(atr, SL_ATRMult);
   double tp_dist = StopDistance(atr, TP_ATRMult);
   int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   double sl = NormalizeDouble(bid + sl_dist, digits);
   double tp = NormalizeDouble(bid - tp_dist, digits);
   double lots = CalcLots(sl_dist);
   if(lots <= 0.0)
      return;

   if(!trade.Sell(lots, _Symbol, bid, sl, tp, "ScalperPro v5.01 Sell"))
      Print("Sell failed. Retcode=", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
  }

//+------------------------------------------------------------------+
//| Position size from risk percent                                  |
//+------------------------------------------------------------------+
double CalcLots(const double sl_distance)
  {
   double equity     = AccountInfoDouble(ACCOUNT_EQUITY);
   double tick_size  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tick_value = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double vol_min    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vol_max    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vol_step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if(equity <= 0.0 || sl_distance <= 0.0 || tick_size <= 0.0 || tick_value <= 0.0 || vol_step <= 0.0)
      return(0.0);

   double risk_money = equity * RiskPercent / 100.0;
   double ticks      = sl_distance / tick_size;
   double loss_per_lot = ticks * tick_value;
   if(loss_per_lot <= 0.0)
      return(0.0);

   double lots = risk_money / loss_per_lot;
   lots = MathFloor(lots / vol_step) * vol_step;
   if(lots < vol_min)
      lots = vol_min;
   if(lots > vol_max)
      lots = vol_max;

   double margin = 0.0;
   if(!OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, lots, SymbolInfoDouble(_Symbol, SYMBOL_ASK), margin))
      return(0.0);
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
      return(0.0);

   int vol_digits = 2;
   if(vol_step < 0.01)
      vol_digits = 3;
   if(vol_step < 0.001)
      vol_digits = 4;
   return(NormalizeDouble(lots, vol_digits));
  }

//+------------------------------------------------------------------+
//| Count positions belonging to this EA                             |
//+------------------------------------------------------------------+
int CountOurPositions()
  {
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!posinfo.SelectByIndex(i))
         continue;
      if(posinfo.Symbol() == _Symbol && (ulong)posinfo.Magic() == MagicNumber)
         count++;
     }
   return(count);
  }

//+------------------------------------------------------------------+
//| Close every position owned by this EA                            |
//+------------------------------------------------------------------+
void CloseAllOurPositions()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!posinfo.SelectByIndex(i))
         continue;
      if(posinfo.Symbol() != _Symbol || (ulong)posinfo.Magic() != MagicNumber)
         continue;
      trade.PositionClose(posinfo.Ticket());
     }

   for(int j = OrdersTotal() - 1; j >= 0; j--)
     {
      if(!ordinfo.SelectByIndex(j))
         continue;
      if(ordinfo.Symbol() != _Symbol || (ulong)ordinfo.Magic() != MagicNumber)
         continue;
      trade.OrderDelete(ordinfo.Ticket());
     }
  }

//+------------------------------------------------------------------+
//| 15% drawdown equity kill switch                                  |
//+------------------------------------------------------------------+
bool CheckEquityKillSwitch()
  {
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   if(equity > g_peak_equity)
      g_peak_equity = equity;

   if(g_peak_equity <= 0.0)
      return(g_kill_switch);

   double dd = (g_peak_equity - equity) / g_peak_equity * 100.0;
   if(dd >= MaxDrawdownPercent)
     {
      if(!g_kill_switch)
         Print("Equity kill switch: drawdown ", DoubleToString(dd, 2),
               "% reached the ", DoubleToString(MaxDrawdownPercent, 2), "% limit.");
      g_kill_switch = true;
      CloseAllOurPositions();
      return(true);
     }
   return(g_kill_switch);
  }

//+------------------------------------------------------------------+
//| Spread sampling and entry filter                                 |
//+------------------------------------------------------------------+
void UpdateSpreadAverage()
  {
   double spread = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread <= 0.0)
      return;

   if(g_spread_samples < SpreadAvgPeriod)
     {
      g_spread_sum += spread;
      g_spread_samples++;
     }
   else
     {
      double avg = g_spread_sum / (double)g_spread_samples;
      g_spread_sum = avg * (SpreadAvgPeriod - 1) + spread;
     }
  }

bool SpreadAllowsEntry()
  {
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > MaxSpreadPoints)
      return(false);

   if(g_spread_samples > 0)
     {
      double avg = g_spread_sum / (double)g_spread_samples;
      if(avg > 0.0 && (double)spread > avg * SpreadAvgMult)
         return(false);
     }
   return(true);
  }

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
bool IsNewM1Bar()
  {
   datetime t = iTime(_Symbol, PERIOD_M1, 0);
   if(t == 0)
      return(false);
   if(t == g_last_bar_time)
      return(false);
   g_last_bar_time = t;
   return(true);
  }

double MinStopDistance()
  {
   double point      = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   int    stops_lvl  = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   int    freeze_lvl = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   int    min_pts    = MathMax(MinStopPoints, MathMax(stops_lvl, freeze_lvl) + 1);
   return(min_pts * point);
  }

double StopDistance(const double atr, const double mult)
  {
   double dist = atr * mult;
   double min_dist = MinStopDistance();
   if(dist < min_dist)
      dist = min_dist;
   return(dist);
  }

bool StopsAreValid(const double sl, const double price, const bool is_buy)
  {
   double min_dist = MinStopDistance();
   if(is_buy)
      return((price - sl) >= min_dist);
   return((sl - price) >= min_dist);
  }
//+------------------------------------------------------------------+
