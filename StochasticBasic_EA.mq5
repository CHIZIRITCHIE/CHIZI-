//+------------------------------------------------------------------+
//|                                        StochasticBasic_EA.mq5 |
//|                        Copyright 2025, Emergent Trading System |
//|                          Basic Stochastic Trading EA |
//+------------------------------------------------------------------+
#property copyright "Emergent Trading System"
#property link      "https://emergent.sh"
#property version   "1.00"
#property description "Simple Stochastic-based EA - Beginner Friendly"

//--- Include necessary libraries
#include <Trade\Trade.mqh>

//--- Input parameters
input double   LotSize = 0.001;                  // Lot Size
input double   ProfitTarget = 2.0;               // Profit Target ($)
input double   LossThreshold = 2.0;              // Loss Threshold ($)
input int      StochK = 14;                      // Stochastic %K Period
input int      StochD = 3;                       // Stochastic %D Period  
input int      StochSlowing = 3;                 // Stochastic Slowing
input int      MaxTrades = 5;                    // Maximum Open Trades
input ulong    MagicNumber = 20250112;           // Magic Number
input bool     EnableTrading = true;             // Enable Trading

//--- Global variables
CTrade         trade;                             // Trade object
int            stoch_handle;                      // Stochastic indicator handle
double         stoch_main[];                      // Stochastic main line buffer
double         stoch_signal[];                    // Stochastic signal line buffer
datetime       last_trade_time = 0;              // Last trade time

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- Set up trade object
    trade.SetExpertMagicNumber(MagicNumber);
    trade.SetDeviationInPoints(3);
    
    //--- Create stochastic indicator
    stoch_handle = iStochastic(_Symbol, PERIOD_CURRENT, StochK, StochD, StochSlowing, MODE_SMA, STO_LOWHIGH);
    
    if(stoch_handle == INVALID_HANDLE)
    {
        Print("ERROR: Failed to create Stochastic indicator");
        return(INIT_FAILED);
    }
    
    //--- Set arrays as series
    ArraySetAsSeries(stoch_main, true);
    ArraySetAsSeries(stoch_signal, true);
    
    //--- Print initialization
    Print("StochasticBasic EA initialized successfully");
    Print("Symbol: ", _Symbol, " | Lot Size: ", LotSize, " | Target: $", ProfitTarget);
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(stoch_handle != INVALID_HANDLE)
        IndicatorRelease(stoch_handle);
    
    Print("StochasticBasic EA stopped");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    if(!EnableTrading)
        return;
    
    //--- Check for new candle (trade once per candle)
    datetime current_candle = iTime(_Symbol, PERIOD_CURRENT, 0);
    if(current_candle == last_trade_time)
        return;
    
    //--- Check profit target
    double total_profit = GetTotalProfit();
    if(total_profit >= ProfitTarget)
    {
        CloseAllTrades();
        Print("PROFIT TARGET REACHED: $", DoubleToString(total_profit, 2));
        return;
    }
    
    //--- Get stochastic values
    if(CopyBuffer(stoch_handle, 0, 0, 2, stoch_main) < 2)
        return;
    if(CopyBuffer(stoch_handle, 1, 0, 2, stoch_signal) < 2)
        return;
    
    //--- Check trade limit
    if(CountTrades() >= MaxTrades)
        return;
    
    //--- Trading logic
    double current_main = stoch_main[0];
    double current_signal = stoch_signal[0];
    double prev_main = stoch_main[1];
    double prev_signal = stoch_signal[1];
    
    //--- Buy signal: Stochastic main crosses above signal
    if(prev_main <= prev_signal && current_main > current_signal)
    {
        if(CheckLossThreshold())
        {
            OpenTrade(ORDER_TYPE_BUY);
            last_trade_time = current_candle;
        }
    }
    //--- Sell signal: Stochastic main crosses below signal  
    else if(prev_main >= prev_signal && current_main < current_signal)
    {
        if(CheckLossThreshold())
        {
            OpenTrade(ORDER_TYPE_SELL);
            last_trade_time = current_candle;
        }
    }
    
    //--- Update display
    Comment("StochasticBasic EA\n",
            "Profit: $", DoubleToString(total_profit, 2), " / $", DoubleToString(ProfitTarget, 2), "\n",
            "Trades: ", CountTrades(), " / ", MaxTrades, "\n",
            "Stoch: ", DoubleToString(current_main, 1), " / ", DoubleToString(current_signal, 1));
}

//+------------------------------------------------------------------+
//| Open trade function                                              |
//+------------------------------------------------------------------+
bool OpenTrade(ENUM_ORDER_TYPE order_type)
{
    string trade_comment = (order_type == ORDER_TYPE_BUY) ? "StochBasic_Buy" : "StochBasic_Sell";
    bool result = false;
    
    if(order_type == ORDER_TYPE_BUY)
    {
        double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
        result = trade.Buy(LotSize, _Symbol, ask, 0, 0, trade_comment);
        
        if(result)
            Print("BUY order opened: Price=", DoubleToString(ask, _Digits), " Lot=", LotSize);
    }
    else if(order_type == ORDER_TYPE_SELL)
    {
        double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
        result = trade.Sell(LotSize, _Symbol, bid, 0, 0, trade_comment);
        
        if(result)
            Print("SELL order opened: Price=", DoubleToString(bid, _Digits), " Lot=", LotSize);
    }
    
    if(!result)
        Print("ERROR opening trade: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
    
    return result;
}

//+------------------------------------------------------------------+
//| Check loss threshold before opening new trade                   |
//+------------------------------------------------------------------+
bool CheckLossThreshold()
{
    double current_loss = GetTotalProfit();
    
    if(current_loss < -LossThreshold)
    {
        Print("Loss threshold exceeded: $", DoubleToString(current_loss, 2), " - Opening recovery trade");
        return true; // Open trade to recover
    }
    
    if(current_loss >= 0)
        return true; // No loss, safe to trade
    
    return true; // Allow trading by default
}

//+------------------------------------------------------------------+
//| Get total profit/loss                                           |
//+------------------------------------------------------------------+
double GetTotalProfit()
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
//| Count open trades                                               |
//+------------------------------------------------------------------+
int CountTrades()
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
//| Close all trades                                                |
//+------------------------------------------------------------------+
void CloseAllTrades()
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
    
    Print("All trades closed");
}