//+------------------------------------------------------------------+
//|                                     StochasticAdvanced_EA.mq5 |
//|                        Copyright 2025, Emergent Trading System |
//|                       Advanced Multi-Feature Stochastic EA |
//+------------------------------------------------------------------+
#property copyright "Emergent Trading System"
#property link      "https://emergent.sh"
#property version   "1.00"
#property description "Advanced Stochastic EA with Multi-Timeframe Analysis and AI-like Features"

//--- Include necessary libraries
#include <Trade\Trade.mqh>

//--- Input parameters
input group "=== MAIN TRADING SETTINGS ==="
input double   BaseLotSize = 0.001;              // Base Lot Size
input double   ProfitTargetDaily = 10.0;         // Daily Profit Target ($)
input double   MaxDailyLoss = 5.0;               // Max Daily Loss ($)
input double   LossRecoveryThreshold = 2.0;      // Loss Recovery Threshold ($)
input int      MaxPositions = 8;                 // Maximum Positions
input bool     EnableTrading = true;             // Enable Trading

input group "=== STOCHASTIC SETTINGS ==="
input int      StochK_Fast = 14;                 // Fast Stochastic %K
input int      StochD_Fast = 3;                  // Fast Stochastic %D
input int      StochSlowing_Fast = 3;            // Fast Stochastic Slowing
input int      StochK_Slow = 21;                 // Slow Stochastic %K
input int      StochD_Slow = 5;                  // Slow Stochastic %D
input int      StochSlowing_Slow = 5;            // Slow Stochastic Slowing

input group "=== MULTI-TIMEFRAME ANALYSIS ==="
input bool     UseMultiTimeframe = true;         // Use Multi-Timeframe Analysis
input ENUM_TIMEFRAMES HigherTimeframe = PERIOD_H1; // Higher Timeframe
input bool     RequireHTF_Confirmation = true;   // Require HTF Confirmation

input group "=== ADVANCED FEATURES ==="
input bool     UseVolatilityFilter = true;       // Use Volatility Filter
input bool     UseTimeFilter = true;             // Use Time Filter
input int      TradingStartHour = 2;             // Trading Start Hour (GMT)
input int      TradingEndHour = 22;              // Trading End Hour (GMT)
input double   MinVolatility = 0.0005;           // Minimum Volatility (ATR)
input double   MaxVolatility = 0.0050;           // Maximum Volatility (ATR)

input group "=== RISK MANAGEMENT ==="
input double   RiskMultiplier = 1.5;             // Risk Multiplier for Recovery
input int      MaxRecoveryLevels = 4;            // Max Recovery Levels
input bool     UseTrailingStop = false;          // Use Trailing Stop
input int      TrailingStopPoints = 50;          // Trailing Stop Points
input bool     UseBreakEven = true;              // Use Break Even
input int      BreakEvenPoints = 30;             // Break Even Points

input group "=== SYSTEM SETTINGS ==="
input ulong    MagicNumber = 20250113;           // Magic Number
input int      Slippage = 5;                     // Slippage in Points
input string   TradePrefix = "StochAdv";         // Trade Comment Prefix

//--- Global variables
CTrade         trade;                             // Trade object

// Indicator handles
int            stoch_fast_handle;                 // Fast stochastic handle
int            stoch_slow_handle;                 // Slow stochastic handle  
int            stoch_htf_handle;                  // Higher timeframe stochastic
int            atr_handle;                        // ATR handle

// Indicator buffers
double         stoch_fast_main[], stoch_fast_signal[];
double         stoch_slow_main[], stoch_slow_signal[];
double         stoch_htf_main[], stoch_htf_signal[];
double         atr_buffer[];

// Trading state variables
double         daily_profit = 0.0;               // Current daily profit
double         current_lot_size;                 // Current lot size
int            recovery_level = 0;               // Current recovery level
bool           buy_sequence = false;             // Buy sequence active
bool           sell_sequence = false;            // Sell sequence active
datetime       last_trade_time = 0;              // Last trade time
datetime       daily_reset_time = 0;             // Daily reset time

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- Initialize trade object
    trade.SetExpertMagicNumber(MagicNumber);
    trade.SetDeviationInPoints(Slippage);
    
    //--- Create indicator handles
    stoch_fast_handle = iStochastic(_Symbol, PERIOD_CURRENT, StochK_Fast, StochD_Fast, StochSlowing_Fast, MODE_SMA, STO_LOWHIGH);
    stoch_slow_handle = iStochastic(_Symbol, PERIOD_CURRENT, StochK_Slow, StochD_Slow, StochSlowing_Slow, MODE_SMA, STO_LOWHIGH);
    atr_handle = iATR(_Symbol, PERIOD_CURRENT, 14);
    
    if(UseMultiTimeframe)
        stoch_htf_handle = iStochastic(_Symbol, HigherTimeframe, StochK_Slow, StochD_Slow, StochSlowing_Slow, MODE_SMA, STO_LOWHIGH);
    
    //--- Validate handles
    if(stoch_fast_handle == INVALID_HANDLE || stoch_slow_handle == INVALID_HANDLE || atr_handle == INVALID_HANDLE)
    {
        Print("ERROR: Failed to create indicator handles");
        return(INIT_FAILED);
    }
    
    if(UseMultiTimeframe && stoch_htf_handle == INVALID_HANDLE)
    {
        Print("ERROR: Failed to create higher timeframe stochastic handle");
        return(INIT_FAILED);
    }
    
    //--- Set arrays as series
    ArraySetAsSeries(stoch_fast_main, true);
    ArraySetAsSeries(stoch_fast_signal, true);
    ArraySetAsSeries(stoch_slow_main, true);
    ArraySetAsSeries(stoch_slow_signal, true);
    ArraySetAsSeries(stoch_htf_main, true);
    ArraySetAsSeries(stoch_htf_signal, true);
    ArraySetAsSeries(atr_buffer, true);
    
    //--- Initialize variables
    current_lot_size = BaseLotSize;
    daily_reset_time = TimeCurrent();
    
    //--- Set timer for display updates
    EventSetTimer(1);
    
    PrintInitializationInfo();
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //--- Release indicator handles
    if(stoch_fast_handle != INVALID_HANDLE) IndicatorRelease(stoch_fast_handle);
    if(stoch_slow_handle != INVALID_HANDLE) IndicatorRelease(stoch_slow_handle);
    if(stoch_htf_handle != INVALID_HANDLE) IndicatorRelease(stoch_htf_handle);
    if(atr_handle != INVALID_HANDLE) IndicatorRelease(atr_handle);
    
    EventKillTimer();
    Print("StochasticAdvanced EA stopped");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    if(!EnableTrading) return;
    
    //--- Check daily reset
    CheckDailyReset();
    
    //--- Update daily profit
    daily_profit = CalculateDailyProfit();
    
    //--- Check daily limits
    if(daily_profit >= ProfitTargetDaily)
    {
        CloseAllPositions("Daily profit target reached");
        EnableTrading = false;
        Print("DAILY PROFIT TARGET REACHED: $", DoubleToString(daily_profit, 2));
        return;
    }
    
    if(daily_profit <= -MaxDailyLoss)
    {
        CloseAllPositions("Daily loss limit reached");
        EnableTrading = false;
        Print("DAILY LOSS LIMIT REACHED: $", DoubleToString(daily_profit, 2));
        return;
    }
    
    //--- Check for new candle
    datetime current_candle = iTime(_Symbol, PERIOD_CURRENT, 0);
    if(current_candle == last_trade_time) return;
    
    //--- Get all indicator values
    if(!GetIndicatorValues()) return;
    
    //--- Apply filters
    if(!PassesAllFilters()) return;
    
    //--- Check position limits
    if(CountPositions() >= MaxPositions) return;
    
    //--- Execute advanced trading logic
    ExecuteAdvancedTradingLogic();
    
    //--- Handle existing positions
    ManageExistingPositions();
    
    last_trade_time = current_candle;
}

//+------------------------------------------------------------------+
//| Get all indicator values                                         |
//+------------------------------------------------------------------+
bool GetIndicatorValues()
{
    //--- Get fast stochastic
    if(CopyBuffer(stoch_fast_handle, 0, 0, 3, stoch_fast_main) < 3) return false;
    if(CopyBuffer(stoch_fast_handle, 1, 0, 3, stoch_fast_signal) < 3) return false;
    
    //--- Get slow stochastic
    if(CopyBuffer(stoch_slow_handle, 0, 0, 3, stoch_slow_main) < 3) return false;
    if(CopyBuffer(stoch_slow_handle, 1, 0, 3, stoch_slow_signal) < 3) return false;
    
    //--- Get ATR
    if(CopyBuffer(atr_handle, 0, 0, 2, atr_buffer) < 2) return false;
    
    //--- Get higher timeframe stochastic if enabled
    if(UseMultiTimeframe)
    {
        if(CopyBuffer(stoch_htf_handle, 0, 0, 2, stoch_htf_main) < 2) return false;
        if(CopyBuffer(stoch_htf_handle, 1, 0, 2, stoch_htf_signal) < 2) return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Check all filters                                               |
//+------------------------------------------------------------------+
bool PassesAllFilters()
{
    //--- Time filter
    if(UseTimeFilter)
    {
        MqlDateTime time_struct;
        TimeToStruct(TimeCurrent(), time_struct);
        if(time_struct.hour < TradingStartHour || time_struct.hour > TradingEndHour)
            return false;
    }
    
    //--- Volatility filter
    if(UseVolatilityFilter)
    {
        double current_atr = atr_buffer[0];
        if(current_atr < MinVolatility || current_atr > MaxVolatility)
            return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Execute advanced trading logic                                  |
//+------------------------------------------------------------------+
void ExecuteAdvancedTradingLogic()
{
    //--- Get current and previous values
    double fast_main_curr = stoch_fast_main[0];
    double fast_signal_curr = stoch_fast_signal[0];
    double fast_main_prev = stoch_fast_main[1];
    double fast_signal_prev = stoch_fast_signal[1];
    
    double slow_main_curr = stoch_slow_main[0];
    double slow_signal_curr = stoch_slow_signal[0];
    
    //--- Check for crossovers
    bool fast_bullish_cross = (fast_main_prev <= fast_signal_prev) && (fast_main_curr > fast_signal_curr);
    bool fast_bearish_cross = (fast_main_prev >= fast_signal_prev) && (fast_main_curr < fast_signal_curr);
    
    //--- Higher timeframe confirmation
    bool htf_bullish = true, htf_bearish = true;
    if(UseMultiTimeframe && RequireHTF_Confirmation)
    {
        htf_bullish = stoch_htf_main[0] > stoch_htf_signal[0];
        htf_bearish = stoch_htf_main[0] < stoch_htf_signal[0];
    }
    
    //--- Advanced signal generation
    bool strong_buy_signal = fast_bullish_cross && slow_main_curr > slow_signal_curr && 
                            fast_main_curr < 30 && htf_bullish;
                            
    bool strong_sell_signal = fast_bearish_cross && slow_main_curr < slow_signal_curr && 
                             fast_main_curr > 70 && htf_bearish;
    
    //--- Execute trades based on signals and current state
    if(!buy_sequence && !sell_sequence)
    {
        if(strong_buy_signal)
        {
            StartBuySequence();
        }
        else if(strong_sell_signal)
        {
            StartSellSequence();
        }
    }
    else
    {
        //--- Handle recovery logic
        HandleRecoveryLogic();
    }
}

//+------------------------------------------------------------------+
//| Start buy sequence                                              |
//+------------------------------------------------------------------+
void StartBuySequence()
{
    if(OpenPosition(ORDER_TYPE_BUY, current_lot_size))
    {
        buy_sequence = true;
        recovery_level = 0;
        Print("BUY SEQUENCE STARTED - Lot: ", current_lot_size);
    }
}

//+------------------------------------------------------------------+
//| Start sell sequence                                             |
//+------------------------------------------------------------------+
void StartSellSequence()
{
    if(OpenPosition(ORDER_TYPE_SELL, current_lot_size))
    {
        sell_sequence = true;
        recovery_level = 0;
        Print("SELL SEQUENCE STARTED - Lot: ", current_lot_size);
    }
}

//+------------------------------------------------------------------+
//| Handle recovery logic                                           |
//+------------------------------------------------------------------+
void HandleRecoveryLogic()
{
    double current_loss = GetSequenceProfit();
    
    if(current_loss <= -LossRecoveryThreshold && recovery_level < MaxRecoveryLevels)
    {
        double recovery_lot = current_lot_size * RiskMultiplier;
        
        if(buy_sequence)
        {
            if(OpenPosition(ORDER_TYPE_SELL, recovery_lot)) // Counter trade
            {
                recovery_level++;
                current_lot_size = recovery_lot;
                Print("BUY RECOVERY LEVEL ", recovery_level, " - Counter SELL Lot: ", recovery_lot);
            }
        }
        else if(sell_sequence)
        {
            if(OpenPosition(ORDER_TYPE_BUY, recovery_lot)) // Counter trade
            {
                recovery_level++;
                current_lot_size = recovery_lot;
                Print("SELL RECOVERY LEVEL ", recovery_level, " - Counter BUY Lot: ", recovery_lot);
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Open position with advanced features                           |
//+------------------------------------------------------------------+
bool OpenPosition(ENUM_ORDER_TYPE order_type, double lot_size)
{
    string comment = TradePrefix + "_" + ((order_type == ORDER_TYPE_BUY) ? "B" : "S") + "_L" + IntegerToString(recovery_level);
    
    bool result = false;
    if(order_type == ORDER_TYPE_BUY)
    {
        double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
        result = trade.Buy(lot_size, _Symbol, ask, 0, 0, comment);
    }
    else
    {
        double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
        result = trade.Sell(lot_size, _Symbol, bid, 0, 0, comment);
    }
    
    if(result)
        Print("Position opened: ", comment, " Lot: ", lot_size);
    else
        Print("ERROR opening position: ", trade.ResultRetcode());
    
    return result;
}

//+------------------------------------------------------------------+
//| Manage existing positions                                       |
//+------------------------------------------------------------------+
void ManageExistingPositions()
{
    if(!UseBreakEven && !UseTrailingStop) return;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        if(PositionGetTicket(i) > 0)
        {
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {
                ulong ticket = PositionGetInteger(POSITION_TICKET);
                double open_price = PositionGetDouble(POSITION_PRICE_OPEN);
                double current_sl = PositionGetDouble(POSITION_SL);
                ENUM_POSITION_TYPE pos_type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
                
                //--- Break even management
                if(UseBreakEven && current_sl == 0)
                {
                    double current_price = (pos_type == POSITION_TYPE_BUY) ? 
                                          SymbolInfoDouble(_Symbol, SYMBOL_BID) : 
                                          SymbolInfoDouble(_Symbol, SYMBOL_ASK);
                    
                    double profit_points = MathAbs(current_price - open_price) / _Point;
                    
                    if(profit_points >= BreakEvenPoints)
                    {
                        double new_sl = open_price;
                        trade.PositionModify(ticket, new_sl, 0);
                        Print("Break even set for ticket: ", ticket);
                    }
                }
                
                //--- Trailing stop management
                if(UseTrailingStop)
                {
                    // Implement trailing stop logic here
                }
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Calculate daily profit                                          |
//+------------------------------------------------------------------+
double CalculateDailyProfit()
{
    double total = 0.0;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        if(PositionGetTicket(i) > 0)
        {
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {
                total += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
            }
        }
    }
    
    return total;
}

//+------------------------------------------------------------------+
//| Get sequence-specific profit                                    |
//+------------------------------------------------------------------+
double GetSequenceProfit()
{
    // For simplicity, return total profit
    // In advanced implementation, track sequence-specific trades
    return CalculateDailyProfit();
}

//+------------------------------------------------------------------+
//| Count positions                                                 |
//+------------------------------------------------------------------+
int CountPositions()
{
    int count = 0;
    
    for(int i = 0; i < PositionsTotal(); i++)
    {
        if(PositionGetTicket(i) > 0)
        {
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {
                count++;
            }
        }
    }
    
    return count;
}

//+------------------------------------------------------------------+
//| Close all positions                                            |
//+------------------------------------------------------------------+
void CloseAllPositions(string reason)
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(PositionGetTicket(i) > 0)
        {
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {
                ulong ticket = PositionGetInteger(POSITION_TICKET);
                trade.PositionClose(ticket);
            }
        }
    }
    
    ResetSequence();
    Print("All positions closed: ", reason);
}

//+------------------------------------------------------------------+
//| Reset trading sequence                                          |
//+------------------------------------------------------------------+
void ResetSequence()
{
    buy_sequence = false;
    sell_sequence = false;
    recovery_level = 0;
    current_lot_size = BaseLotSize;
}

//+------------------------------------------------------------------+
//| Check daily reset                                              |
//+------------------------------------------------------------------+
void CheckDailyReset()
{
    MqlDateTime current_time, reset_time;
    TimeToStruct(TimeCurrent(), current_time);
    TimeToStruct(daily_reset_time, reset_time);
    
    if(current_time.day != reset_time.day)
    {
        daily_profit = 0.0;
        daily_reset_time = TimeCurrent();
        EnableTrading = true;
        Print("Daily reset performed");
    }
}

//+------------------------------------------------------------------+
//| Print initialization info                                       |
//+------------------------------------------------------------------+
void PrintInitializationInfo()
{
    Print("===============================================");
    Print("StochasticAdvanced EA Initialized");
    Print("Symbol: ", _Symbol);
    Print("Base Lot: ", BaseLotSize);
    Print("Daily Target: $", ProfitTargetDaily);
    Print("Max Daily Loss: $", MaxDailyLoss);
    Print("Multi-Timeframe: ", UseMultiTimeframe ? "ON" : "OFF");
    Print("Volatility Filter: ", UseVolatilityFilter ? "ON" : "OFF");
    Print("Time Filter: ", UseTimeFilter ? "ON" : "OFF");
    Print("===============================================");
}

//+------------------------------------------------------------------+
//| Timer event handler                                             |
//+------------------------------------------------------------------+
void OnTimer()
{
    string display = "";
    display += "=== StochasticAdvanced EA ===\n";
    display += "Daily P&L: $" + DoubleToString(daily_profit, 2) + " / $" + DoubleToString(ProfitTargetDaily, 2) + "\n";
    display += "Positions: " + IntegerToString(CountPositions()) + " / " + IntegerToString(MaxPositions) + "\n";
    display += "Recovery Level: " + IntegerToString(recovery_level) + "\n";
    display += "Current Lot: " + DoubleToString(current_lot_size, 3) + "\n";
    
    if(ArraySize(stoch_fast_main) > 0)
    {
        display += "Fast Stoch: " + DoubleToString(stoch_fast_main[0], 1) + " / " + DoubleToString(stoch_fast_signal[0], 1) + "\n";
        display += "Slow Stoch: " + DoubleToString(stoch_slow_main[0], 1) + " / " + DoubleToString(stoch_slow_signal[0], 1) + "\n";
    }
    
    if(UseMultiTimeframe && ArraySize(stoch_htf_main) > 0)
        display += "HTF Stoch: " + DoubleToString(stoch_htf_main[0], 1) + " / " + DoubleToString(stoch_htf_signal[0], 1) + "\n";
    
    display += "Sequence: ";
    if(buy_sequence) display += "BUY ACTIVE";
    else if(sell_sequence) display += "SELL ACTIVE";
    else display += "WAITING";
    
    Comment(display);
}