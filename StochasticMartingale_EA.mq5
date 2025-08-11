//+------------------------------------------------------------------+
//|                                     StochasticMartingale_EA.mq5 |
//|                        Copyright 2025, Emergent Trading System |
//|                      Professional Stochastic Martingale EA |
//+------------------------------------------------------------------+
#property copyright "Emergent Trading System"
#property link      "https://emergent.sh"
#property version   "1.00"
#property description "Professional Stochastic-based EA with Martingale position management"

//--- Include necessary libraries
#include <Trade\Trade.mqh>

//--- Input parameters
input group "=== TRADING SETTINGS ==="
input double   InitialLotSize = 0.001;           // Initial Lot Size
input double   ProfitTarget = 2.0;               // Profit Target ($)
input double   LossThreshold = 2.0;              // Loss Threshold ($)
input int      MaxTrades = 10;                   // Maximum Open Trades
input bool     EnableTrading = true;             // Enable Trading

input group "=== STOCHASTIC SETTINGS ==="
input int      StochK = 14;                      // Stochastic %K Period
input int      StochD = 3;                       // Stochastic %D Period  
input int      StochSlowing = 3;                 // Stochastic Slowing
input double   StochOversold = 20.0;             // Oversold Level
input double   StochOverbought = 80.0;           // Overbought Level

input group "=== RISK MANAGEMENT ==="
input double   MaxLotSize = 1.0;                 // Maximum Lot Size
input double   LotMultiplier = 2.0;              // Lot Multiplier on Loss
input int      MaxMartingaleSteps = 5;           // Max Martingale Steps
input bool     UseStopLoss = false;              // Use Stop Loss
input int      StopLossPoints = 100;             // Stop Loss in Points

input group "=== ADVANCED SETTINGS ==="
input ulong    MagicNumber = 20250111;           // Magic Number
input int      Slippage = 3;                     // Slippage in Points
input bool     TradeOnNewCandle = true;          // Trade Only on New Candle
input bool     CloseOppositeOnSignal = false;    // Close Opposite Trades on New Signal
input string   TradeComment = "StochMartingale"; // Trade Comment

//--- Global variables
CTrade         trade;                             // Trade object
int            stoch_handle;                      // Stochastic indicator handle
double         stoch_main[];                      // Stochastic main line buffer
double         stoch_signal[];                    // Stochastic signal line buffer

// Strategy state variables
double         current_lot_size;                  // Current lot size
double         initial_buy_price = 0;             // Initial buy price
double         initial_sell_price = 0;            // Initial sell price
bool           buy_sequence_active = false;       // Buy sequence flag
bool           sell_sequence_active = false;      // Sell sequence flag
int            martingale_step_buy = 0;           // Current martingale step for buy
int            martingale_step_sell = 0;          // Current martingale step for sell
datetime       last_candle_time = 0;              // Last candle time
double         session_profit = 0.0;              // Current session profit

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- Set magic number for trade object
    trade.SetExpertMagicNumber(MagicNumber);
    trade.SetDeviationInPoints(Slippage);
    
    //--- Initialize variables
    current_lot_size = InitialLotSize;
    
    //--- Create stochastic indicator handle
    stoch_handle = iStochastic(_Symbol, PERIOD_CURRENT, StochK, StochD, StochSlowing, MODE_SMA, STO_LOWHIGH);
    
    if(stoch_handle == INVALID_HANDLE)
    {
        Print("ERROR: Failed to create Stochastic indicator handle: ", GetLastError());
        return(INIT_FAILED);
    }
    
    //--- Set arrays as series
    ArraySetAsSeries(stoch_main, true);
    ArraySetAsSeries(stoch_signal, true);
    
    //--- Validate input parameters
    if(!ValidateInputs())
        return(INIT_PARAMETERS_INCORRECT);
    
    //--- Print initialization info
    PrintInitInfo();
    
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
    
    //--- Print final statistics
    PrintFinalStats();
    
    Print("StochasticMartingale EA deinitialized. Reason: ", reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    if(!EnableTrading) 
        return;
    
    //--- Check for new candle if required
    if(TradeOnNewCandle)
    {
        datetime current_candle_time = iTime(_Symbol, PERIOD_CURRENT, 0);
        if(current_candle_time == last_candle_time) 
            return;
        last_candle_time = current_candle_time;
    }
    
    //--- Update session profit
    session_profit = CalculateTotalProfit();
    
    //--- Check profit target
    if(session_profit >= ProfitTarget)
    {
        CloseAllTrades("Profit Target Reached");
        ResetStrategy();
        Print("PROFIT TARGET REACHED: $", DoubleToString(session_profit, 2));
        return;
    }
    
    //--- Get stochastic values
    if(!GetStochasticValues())
        return;
    
    //--- Check maximum trades limit
    int total_trades = CountTrades();
    if(total_trades >= MaxTrades) 
    {
        Comment("Max trades reached: ", total_trades, "/", MaxTrades);
        return;
    }
    
    //--- Execute main trading logic
    ExecuteTradingLogic();
    
    //--- Update display
    UpdateDisplay();
}

//+------------------------------------------------------------------+
//| Get Stochastic indicator values                                  |
//+------------------------------------------------------------------+
bool GetStochasticValues()
{
    if(CopyBuffer(stoch_handle, 0, 0, 3, stoch_main) < 3)
    {
        Print("ERROR: Failed to get Stochastic main line values: ", GetLastError());
        return false;
    }
    
    if(CopyBuffer(stoch_handle, 1, 0, 3, stoch_signal) < 3)
    {
        Print("ERROR: Failed to get Stochastic signal line values: ", GetLastError());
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
    double prev_main = stoch_main[1];
    double prev_signal = stoch_signal[1];
    
    //--- Check for stochastic crossovers
    bool bullish_cross = (prev_main <= prev_signal) && (current_main > current_signal);
    bool bearish_cross = (prev_main >= prev_signal) && (current_main < current_signal);
    
    //--- Initial entry logic (when no sequence is active)
    if(!buy_sequence_active && !sell_sequence_active)
    {
        if(bullish_cross && current_main < StochOversold)
        {
            StartBuySequence();
        }
        else if(bearish_cross && current_main > StochOverbought)
        {
            StartSellSequence();
        }
    }
    else
    {
        //--- Handle existing trading sequences
        HandleTradeSequence();
        
        //--- Handle opposite signals if enabled
        if(CloseOppositeOnSignal)
        {
            if(bearish_cross && buy_sequence_active)
            {
                CloseAllTrades("Opposite Signal");
                ResetStrategy();
                StartSellSequence();
            }
            else if(bullish_cross && sell_sequence_active)
            {
                CloseAllTrades("Opposite Signal");
                ResetStrategy();
                StartBuySequence();
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Start buy trading sequence                                       |
//+------------------------------------------------------------------+
void StartBuySequence()
{
    if(OpenBuyTrade())
    {
        buy_sequence_active = true;
        initial_buy_price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
        martingale_step_buy = 1;
        current_lot_size = InitialLotSize;
        
        Print("BUY SEQUENCE STARTED at price: ", DoubleToString(initial_buy_price, _Digits));
    }
}

//+------------------------------------------------------------------+
//| Start sell trading sequence                                      |
//+------------------------------------------------------------------+
void StartSellSequence()
{
    if(OpenSellTrade())
    {
        sell_sequence_active = true;
        initial_sell_price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
        martingale_step_sell = 1;
        current_lot_size = InitialLotSize;
        
        Print("SELL SEQUENCE STARTED at price: ", DoubleToString(initial_sell_price, _Digits));
    }
}

//+------------------------------------------------------------------+
//| Open Buy Trade                                                   |
//+------------------------------------------------------------------+
bool OpenBuyTrade()
{
    double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double sl = UseStopLoss ? ask - StopLossPoints * _Point : 0;
    
    if(trade.Buy(current_lot_size, _Symbol, ask, sl, 0, TradeComment + "_B"))
    {
        Print("BUY OPENED: Lot=", DoubleToString(current_lot_size, 2), 
              " Price=", DoubleToString(ask, _Digits), 
              " Ticket=", trade.ResultOrder());
        return true;
    }
    else
    {
        Print("ERROR opening BUY: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
        return false;
    }
}

//+------------------------------------------------------------------+
//| Open Sell Trade                                                  |
//+------------------------------------------------------------------+
bool OpenSellTrade()
{
    double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double sl = UseStopLoss ? bid + StopLossPoints * _Point : 0;
    
    if(trade.Sell(current_lot_size, _Symbol, bid, sl, 0, TradeComment + "_S"))
    {
        Print("SELL OPENED: Lot=", DoubleToString(current_lot_size, 2), 
              " Price=", DoubleToString(bid, _Digits), 
              " Ticket=", trade.ResultOrder());
        return true;
    }
    else
    {
        Print("ERROR opening SELL: ", trade.ResultRetcode(), " - ", trade.ResultRetcodeDescription());
        return false;
    }
}

//+------------------------------------------------------------------+
//| Handle trade sequence logic (Martingale)                        |
//+------------------------------------------------------------------+
void HandleTradeSequence()
{
    double current_ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    double current_bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    
    //--- Handle buy sequence
    if(buy_sequence_active)
    {
        double unrealized_loss = (initial_buy_price - current_bid) / _Point * PointValuePerLot();
        
        if(unrealized_loss >= LossThreshold && martingale_step_buy < MaxMartingaleSteps)
        {
            current_lot_size = MathMin(current_lot_size * LotMultiplier, MaxLotSize);
            
            if(OpenSellTrade())  // Open counter trade
            {
                martingale_step_buy++;
                Print("MARTINGALE BUY STEP: ", martingale_step_buy, " Loss: $", DoubleToString(unrealized_loss, 2));
            }
        }
        else if(current_ask > initial_buy_price) // Price recovered
        {
            if(martingale_step_buy < MaxMartingaleSteps)
            {
                current_lot_size = MathMin(current_lot_size * LotMultiplier, MaxLotSize);
                OpenBuyTrade(); // Add to position
                martingale_step_buy++;
            }
        }
    }
    
    //--- Handle sell sequence
    if(sell_sequence_active)
    {
        double unrealized_loss = (current_ask - initial_sell_price) / _Point * PointValuePerLot();
        
        if(unrealized_loss >= LossThreshold && martingale_step_sell < MaxMartingaleSteps)
        {
            current_lot_size = MathMin(current_lot_size * LotMultiplier, MaxLotSize);
            
            if(OpenBuyTrade())  // Open counter trade
            {
                martingale_step_sell++;
                Print("MARTINGALE SELL STEP: ", martingale_step_sell, " Loss: $", DoubleToString(unrealized_loss, 2));
            }
        }
        else if(current_bid < initial_sell_price) // Price recovered
        {
            if(martingale_step_sell < MaxMartingaleSteps)
            {
                current_lot_size = MathMin(current_lot_size * LotMultiplier, MaxLotSize);
                OpenSellTrade(); // Add to position
                martingale_step_sell++;
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Calculate total profit of all trades                            |
//+------------------------------------------------------------------+
double CalculateTotalProfit()
{
    double total_profit = 0.0;
    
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
void CloseAllTrades(string reason = "Manual Close")
{
    int closed = 0;
    double final_profit = CalculateTotalProfit();
    
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(PositionGetTicket(i) > 0)
        {
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {
                ulong ticket = PositionGetInteger(POSITION_TICKET);
                if(trade.PositionClose(ticket))
                {
                    closed++;
                }
            }
        }
    }
    
    Print("TRADES CLOSED: ", closed, " positions. Reason: ", reason, 
          " Final Profit: $", DoubleToString(final_profit, 2));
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
    martingale_step_buy = 0;
    martingale_step_sell = 0;
    
    Print("STRATEGY RESET - Ready for new signals");
}

//+------------------------------------------------------------------+
//| Validate input parameters                                        |
//+------------------------------------------------------------------+
bool ValidateInputs()
{
    if(InitialLotSize <= 0 || InitialLotSize > MaxLotSize)
    {
        Print("ERROR: Invalid InitialLotSize: ", InitialLotSize);
        return false;
    }
    
    if(ProfitTarget <= 0)
    {
        Print("ERROR: Invalid ProfitTarget: ", ProfitTarget);
        return false;
    }
    
    if(LossThreshold <= 0)
    {
        Print("ERROR: Invalid LossThreshold: ", LossThreshold);
        return false;
    }
    
    if(StochK < 1 || StochD < 1 || StochSlowing < 1)
    {
        Print("ERROR: Invalid Stochastic parameters");
        return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Calculate point value per lot                                    |
//+------------------------------------------------------------------+
double PointValuePerLot()
{
    return SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE) / 
           SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE) * _Point;
}

//+------------------------------------------------------------------+
//| Print initialization information                                 |
//+------------------------------------------------------------------+
void PrintInitInfo()
{
    Print("===============================================");
    Print("StochasticMartingale EA Initialized");
    Print("Symbol: ", _Symbol);
    Print("Initial Lot: ", InitialLotSize);
    Print("Profit Target: $", ProfitTarget);
    Print("Loss Threshold: $", LossThreshold);
    Print("Stochastic: K=", StochK, " D=", StochD, " S=", StochSlowing);
    Print("Magic Number: ", MagicNumber);
    Print("===============================================");
}

//+------------------------------------------------------------------+
//| Print final statistics                                           |
//+------------------------------------------------------------------+
void PrintFinalStats()
{
    double final_profit = CalculateTotalProfit();
    int open_trades = CountTrades();
    
    Print("===============================================");
    Print("FINAL STATISTICS:");
    Print("Open Trades: ", open_trades);
    Print("Current Profit: $", DoubleToString(final_profit, 2));
    Print("Buy Sequence Active: ", buy_sequence_active ? "Yes" : "No");
    Print("Sell Sequence Active: ", sell_sequence_active ? "Yes" : "No");
    Print("===============================================");
}

//+------------------------------------------------------------------+
//| Update display information                                       |
//+------------------------------------------------------------------+
void UpdateDisplay()
{
    string display_text = "";
    display_text += "StochasticMartingale EA\n";
    display_text += "Symbol: " + _Symbol + "\n";
    display_text += "Profit: $" + DoubleToString(session_profit, 2) + " / $" + DoubleToString(ProfitTarget, 2) + "\n";
    display_text += "Trades: " + IntegerToString(CountTrades()) + " / " + IntegerToString(MaxTrades) + "\n";
    display_text += "Stoch: " + DoubleToString(stoch_main[0], 1) + " / " + DoubleToString(stoch_signal[0], 1) + "\n";
    
    if(buy_sequence_active)
        display_text += "BUY Sequence Active (Step: " + IntegerToString(martingale_step_buy) + ")\n";
    if(sell_sequence_active)
        display_text += "SELL Sequence Active (Step: " + IntegerToString(martingale_step_sell) + ")\n";
        
    display_text += "Trading: " + (EnableTrading ? "ON" : "OFF");
    
    Comment(display_text);
}

//+------------------------------------------------------------------+
//| Timer event handler                                              |
//+------------------------------------------------------------------+
void OnTimer()
{
    UpdateDisplay();
}

//+------------------------------------------------------------------+
//| Trade event handler                                              |
//+------------------------------------------------------------------+
void OnTrade()
{
    Print("Trade event occurred at: ", TimeCurrent());
}