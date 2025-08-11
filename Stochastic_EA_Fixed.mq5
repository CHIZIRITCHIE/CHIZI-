//+------------------------------------------------------------------+
//|                                        Stochastic_EA_Fixed.mq5 |
//|                        Copyright 2025, Emergent Trading System |
//|                                   MQL5 Expert Advisor - Fixed |
//+------------------------------------------------------------------+
#property copyright "Emergent Trading System"
#property link      "https://emergent.sh"
#property version   "1.00"
#property description "Stochastic-based Expert Advisor with lot doubling strategy"

//--- Include necessary libraries
#include <Trade\Trade.mqh>

//--- Input parameters
input double   InitialLotSize = 0.001;      // Initial Lot Size
input double   ProfitTarget = 2.0;           // Profit Target ($)
input double   LossThreshold = 2.0;         // Loss Threshold ($)
input int      StochK = 14;                 // Stochastic %K Period
input int      StochD = 3;                  // Stochastic %D Period  
input int      StochSlowing = 3;            // Stochastic Slowing
input int      MaxTrades = 10;              // Maximum Open Trades
input ulong    MagicNumber = 123456;        // Magic Number
input int      Slippage = 3;                // Slippage in points
input ENUM_TIMEFRAMES Timeframe = PERIOD_CURRENT; // Timeframe for signals

//--- Global variables
CTrade         trade;                       // Trade object
int            stoch_handle;                // Stochastic indicator handle
double         stoch_main[];                // Stochastic main line buffer
double         stoch_signal[];              // Stochastic signal line buffer
double         current_lot_size;            // Current lot size
bool           trading_enabled = true;      // Trading enabled flag
double         initial_buy_price = 0;       // Initial buy price
double         initial_sell_price = 0;      // Initial sell price
bool           buy_sequence_active = false; // Buy sequence flag
bool           sell_sequence_active = false;// Sell sequence flag
datetime       last_candle_time = 0;        // Last candle time

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- Set magic number for trade object
    trade.SetExpertMagicNumber(MagicNumber);
    
    //--- Set slippage
    trade.SetDeviationInPoints(Slippage);
    
    //--- Initialize current lot size
    current_lot_size = InitialLotSize;
    
    //--- Create stochastic indicator handle
    stoch_handle = iStochastic(_Symbol, Timeframe, StochK, StochD, StochSlowing, MODE_SMA, STO_LOWHIGH);
    
    if(stoch_handle == INVALID_HANDLE)
    {
        Print("Error creating Stochastic indicator handle: ", GetLastError());
        return(INIT_FAILED);
    }
    
    //--- Set array as series
    ArraySetAsSeries(stoch_main, true);
    ArraySetAsSeries(stoch_signal, true);
    
    //--- Print initialization info
    Print("Expert Advisor initialized successfully");
    Print("Symbol: ", _Symbol);
    Print("Initial Lot Size: ", InitialLotSize);
    Print("Profit Target: $", ProfitTarget);
    Print("Loss Threshold: $", LossThreshold);
    Print("Magic Number: ", MagicNumber);
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    //--- Release indicator handle
    if(stoch_handle != INVALID_HANDLE)
        IndicatorRelease(stoch_handle);
    
    Print("Expert Advisor deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    if(!trading_enabled) 
        return;
    
    //--- Check for new candle
    datetime current_candle_time = iTime(_Symbol, Timeframe, 0);
    if(current_candle_time == last_candle_time) 
        return;
    last_candle_time = current_candle_time;
    
    //--- Calculate total profit
    double total_profit = CalculateTotalProfit();
    
    //--- Close all trades if profit target reached
    if(total_profit >= ProfitTarget)
    {
        CloseAllTrades();
        ResetStrategy();
        Print("Profit target reached: $", total_profit);
        return;
    }
    
    //--- Get stochastic values
    if(!GetStochasticValues())
        return;
    
    //--- Count current trades
    int total_trades = CountTrades();
    if(total_trades >= MaxTrades) 
    {
        Print("Maximum trades reached: ", total_trades);
        return;
    }
    
    //--- Execute trading logic
    ExecuteTradingLogic();
}

//+------------------------------------------------------------------+
//| Get Stochastic indicator values                                  |
//+------------------------------------------------------------------+
bool GetStochasticValues()
{
    //--- Get stochastic values
    if(CopyBuffer(stoch_handle, 0, 0, 2, stoch_main) < 2)
    {
        Print("Error getting Stochastic main line values: ", GetLastError());
        return false;
    }
    
    if(CopyBuffer(stoch_handle, 1, 0, 2, stoch_signal) < 2)
    {
        Print("Error getting Stochastic signal line values: ", GetLastError());
        return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Execute main trading logic                                       |
//+------------------------------------------------------------------+
void ExecuteTradingLogic()
{
    double current_main = stoch_main[0];
    double current_signal = stoch_signal[0];
    
    //--- Initial entry logic (when no sequence is active)
    if(!buy_sequence_active && !sell_sequence_active)
    {
        if(current_main > current_signal)
        {
            OpenBuyTrade();
        }
        else if(current_main < current_signal)
        {
            OpenSellTrade();
        }
    }
    else
    {
        //--- Handle existing trading sequences
        HandleTradeSequence();
    }
}

//+------------------------------------------------------------------+
//| Open Buy Trade                                                   |
//+------------------------------------------------------------------+
bool OpenBuyTrade()
{
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    
    if(trade.Buy(current_lot_size, _Symbol, ask, 0, 0, "Stoch EA Buy"))
    {
        if(!buy_sequence_active)
        {
            initial_buy_price = ask;
            buy_sequence_active = true;
            current_lot_size = InitialLotSize;
        }
        
        Print("Buy trade opened: Lot=", current_lot_size, " Price=", ask, " Ticket=", trade.ResultOrder());
        return true;
    }
    else
    {
        Print("Error opening buy trade: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
        return false;
    }
}

//+------------------------------------------------------------------+
//| Open Sell Trade                                                  |
//+------------------------------------------------------------------+
bool OpenSellTrade()
{
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    
    if(trade.Sell(current_lot_size, _Symbol, bid, 0, 0, "Stoch EA Sell"))
    {
        if(!sell_sequence_active)
        {
            initial_sell_price = bid;
            sell_sequence_active = true;
            current_lot_size = InitialLotSize;
        }
        
        Print("Sell trade opened: Lot=", current_lot_size, " Price=", bid, " Ticket=", trade.ResultOrder());
        return true;
    }
    else
    {
        Print("Error opening sell trade: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
        return false;
    }
}

//+------------------------------------------------------------------+
//| Handle trade sequence logic                                      |
//+------------------------------------------------------------------+
void HandleTradeSequence()
{
    double current_price_buy = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double current_price_sell = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    
    //--- Handle buy sequence
    if(buy_sequence_active)
    {
        double loss_amount = (initial_buy_price - current_price_sell) * current_lot_size * 100000;
        
        if(loss_amount >= LossThreshold)
        {
            current_lot_size *= 2.0;  // Double lot size
            OpenSellTrade();          // Open counter trade
        }
        else if(current_price_buy > initial_buy_price)
        {
            current_lot_size *= 2.0;
            OpenBuyTrade();           // Continue in same direction
        }
    }
    
    //--- Handle sell sequence
    if(sell_sequence_active)
    {
        double loss_amount = (current_price_buy - initial_sell_price) * current_lot_size * 100000;
        
        if(loss_amount >= LossThreshold)
        {
            current_lot_size *= 2.0;  // Double lot size
            OpenBuyTrade();           // Open counter trade
        }
        else if(current_price_sell < initial_sell_price)
        {
            current_lot_size *= 2.0;
            OpenSellTrade();          // Continue in same direction
        }
    }
}

//+------------------------------------------------------------------+
//| Calculate total profit of all trades                            |
//+------------------------------------------------------------------+
double CalculateTotalProfit()
{
    double total_profit = 0.0;
    
    //--- Check all open positions
    for(int i = 0; i < PositionsTotal(); i++)
    {
        if(PositionGetTicket(i) > 0)
        {
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {
                total_profit += PositionGetDouble(POSITION_PROFIT) + 
                               PositionGetDouble(POSITION_SWAP);
            }
        }
    }
    
    return total_profit;
}

//+------------------------------------------------------------------+
//| Count total number of trades                                     |
//+------------------------------------------------------------------+
int CountTrades()
{
    int count = 0;
    
    //--- Count all open positions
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
//| Close all trades                                                 |
//+------------------------------------------------------------------+
void CloseAllTrades()
{
    //--- Close all positions for this symbol and magic number
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(PositionGetTicket(i) > 0)
        {
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {
                ulong ticket = PositionGetInteger(POSITION_TICKET);
                if(!trade.PositionClose(ticket))
                {
                    Print("Error closing position ", ticket, ": ", trade.ResultRetcode());
                }
                else
                {
                    Print("Position closed: ", ticket);
                }
            }
        }
    }
    
    double final_profit = CalculateTotalProfit();
    Print("All trades closed. Final profit: $", final_profit);
}

//+------------------------------------------------------------------+
//| Reset strategy variables                                         |
//+------------------------------------------------------------------+
void ResetStrategy()
{
    current_lot_size = InitialLotSize;
    initial_buy_price = 0;
    initial_sell_price = 0;
    buy_sequence_active = false;
    sell_sequence_active = false;
    
    Print("Strategy reset. Ready for new entry signals.");
}

//+------------------------------------------------------------------+
//| Trade event handler                                              |
//+------------------------------------------------------------------+
void OnTrade()
{
    //--- Handle trade events if needed
    Print("Trade event occurred");
}

//+------------------------------------------------------------------+
//| Timer event handler                                              |
//+------------------------------------------------------------------+
void OnTimer()
{
    //--- Handle timer events if needed
}