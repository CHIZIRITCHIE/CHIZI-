//+------------------------------------------------------------------+
//|                                      StochasticScalper_EA.mq5 |
//|                        Copyright 2025, Emergent Trading System |
//|                           High-Frequency Scalping EA |
//+------------------------------------------------------------------+
#property copyright "Emergent Trading System"
#property link      "https://emergent.sh"
#property version   "1.00"
#property description "High-frequency Stochastic scalping EA for M1/M5 timeframes"

//--- Include necessary libraries
#include <Trade\Trade.mqh>

//--- Input parameters
input group "=== SCALPING SETTINGS ==="
input double   ScalpLotSize = 0.01;              // Scalp Lot Size
input double   QuickProfitTarget = 0.50;         // Quick Profit Target ($)
input double   ScalpLossThreshold = 0.30;        // Scalp Loss Threshold ($)
input int      MaxScalpTrades = 3;               // Max Simultaneous Scalp Trades
input bool     EnableFastScalping = true;        // Enable Fast Scalping

input group "=== STOCHASTIC SCALPING ==="
input int      ScalpStochK = 5;                  // Scalp Stochastic %K (fast)
input int      ScalpStochD = 3;                  // Scalp Stochastic %D  
input int      ScalpStochSlowing = 1;            // Scalp Stochastic Slowing
input double   ScalpOversold = 25.0;             // Scalp Oversold Level
input double   ScalpOverbought = 75.0;           // Scalp Overbought Level
input double   ScalpExtremeOversold = 15.0;      // Extreme Oversold Level
input double   ScalpExtremeOverbought = 85.0;    // Extreme Overbought Level

input group "=== RAPID RECOVERY ==="
input double   RapidRecoveryMultiplier = 1.8;    // Rapid Recovery Multiplier
input int      MaxRecoveryTrades = 2;            // Max Recovery Trades
input bool     UseQuickRecovery = true;          // Use Quick Recovery
input double   RecoverySpeedFactor = 2.0;        // Recovery Speed Factor

input group "=== MICRO MANAGEMENT ==="
input bool     UseTickScalping = false;          // Use Tick-by-Tick Scalping
input int      MinTicksForEntry = 3;             // Minimum Ticks for Entry
input bool     UseMicroTakeProfit = true;        // Use Micro Take Profit
input double   MicroTPPoints = 8.0;              // Micro TP in Points
input double   MicroSLPoints = 12.0;             // Micro SL in Points

input group "=== SYSTEM SETTINGS ==="
input ulong    MagicNumber = 20250114;           // Magic Number
input int      MaxSlippage = 2;                  // Max Slippage
input bool     CloseOnOppositeSignal = true;     // Close on Opposite Signal

//--- Global variables
CTrade         trade;                             // Trade object
int            stoch_scalp_handle;                // Scalp stochastic handle
double         stoch_scalp_main[];                // Scalp stochastic main buffer
double         stoch_scalp_signal[];              // Scalp stochastic signal buffer

// Scalping state variables
double         scalp_session_profit = 0.0;       // Current scalp session profit
double         last_tick_time = 0;               // Last tick time for speed detection
int            tick_counter = 0;                 // Tick counter
double         current_scalp_lot;                // Current scalp lot size
bool           in_rapid_recovery = false;        // Rapid recovery mode
int            recovery_count = 0;               // Recovery trade count
double         recovery_entry_price = 0;         // Recovery entry price

// Micro-management variables
double         last_bid = 0, last_ask = 0;       // Last prices for tick analysis
bool           bullish_momentum = false;         // Bullish momentum detected
bool           bearish_momentum = false;         // Bearish momentum detected

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    //--- Setup trade object for scalping
    trade.SetExpertMagicNumber(MagicNumber);
    trade.SetDeviationInPoints(MaxSlippage);
    trade.SetTypeFilling(ORDER_FILLING_IOC); // Immediate or Cancel for speed
    
    //--- Create scalping stochastic indicator
    stoch_scalp_handle = iStochastic(_Symbol, PERIOD_CURRENT, ScalpStochK, ScalpStochD, ScalpStochSlowing, MODE_SMA, STO_LOWHIGH);
    
    if(stoch_scalp_handle == INVALID_HANDLE)
    {
        Print("ERROR: Failed to create scalping Stochastic indicator");
        return(INIT_FAILED);
    }
    
    //--- Set arrays as series for fast access
    ArraySetAsSeries(stoch_scalp_main, true);
    ArraySetAsSeries(stoch_scalp_signal, true);
    
    //--- Initialize scalping variables
    current_scalp_lot = ScalpLotSize;
    
    //--- Validate scalping parameters
    if(!ValidateScalpingParameters())
        return(INIT_PARAMETERS_INCORRECT);
    
    //--- Print scalping info
    PrintScalpingInitInfo();
    
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    if(stoch_scalp_handle != INVALID_HANDLE)
        IndicatorRelease(stoch_scalp_handle);
    
    Print("StochasticScalper EA stopped - Final profit: $", DoubleToString(scalp_session_profit, 2));
}

//+------------------------------------------------------------------+
//| Expert tick function - High frequency scalping                  |
//+------------------------------------------------------------------+
void OnTick()
{
    if(!EnableFastScalping) return;
    
    //--- Update tick analysis
    UpdateTickAnalysis();
    
    //--- Update session profit
    scalp_session_profit = CalculateScalpProfit();
    
    //--- Quick profit target check
    if(scalp_session_profit >= QuickProfitTarget)
    {
        CloseAllScalpTrades("Quick profit target reached");
        ResetScalpingState();
        Print("SCALP PROFIT TARGET: $", DoubleToString(scalp_session_profit, 2));
        return;
    }
    
    //--- Get stochastic values for scalping
    if(!GetScalpStochasticValues()) return;
    
    //--- Check trade limits
    int scalp_trades = CountScalpTrades();
    if(scalp_trades >= MaxScalpTrades && !in_rapid_recovery) return;
    
    //--- Execute scalping logic based on mode
    if(UseTickScalping)
    {
        ExecuteTickScalpingLogic();
    }
    else
    {
        ExecuteStandardScalpingLogic();
    }
    
    //--- Handle rapid recovery if active
    if(in_rapid_recovery)
    {
        HandleRapidRecovery();
    }
    
    //--- Update scalping display
    UpdateScalpingDisplay();
}

//+------------------------------------------------------------------+
//| Update tick analysis for micro-management                       |
//+------------------------------------------------------------------+
void UpdateTickAnalysis()
{
    double current_bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
    double current_ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
    
    if(last_bid > 0 && last_ask > 0)
    {
        //--- Detect momentum
        if(current_bid > last_bid && current_ask > last_ask)
        {
            bullish_momentum = true;
            bearish_momentum = false;
        }
        else if(current_bid < last_bid && current_ask < last_ask)
        {
            bearish_momentum = true;
            bullish_momentum = false;
        }
    }
    
    last_bid = current_bid;
    last_ask = current_ask;
    tick_counter++;
}

//+------------------------------------------------------------------+
//| Get scalping stochastic values                                  |
//+------------------------------------------------------------------+
bool GetScalpStochasticValues()
{
    if(CopyBuffer(stoch_scalp_handle, 0, 0, 4, stoch_scalp_main) < 4) return false;
    if(CopyBuffer(stoch_scalp_handle, 1, 0, 4, stoch_scalp_signal) < 4) return false;
    
    return true;
}

//+------------------------------------------------------------------+
//| Execute tick-based scalping logic                              |
//+------------------------------------------------------------------+
void ExecuteTickScalpingLogic()
{
    if(tick_counter < MinTicksForEntry) return;
    
    double main_curr = stoch_scalp_main[0];
    double signal_curr = stoch_scalp_signal[0];
    double main_prev = stoch_scalp_main[1];
    double signal_prev = stoch_scalp_signal[1];
    
    //--- Ultra-fast crossover detection
    bool instant_bullish = (main_prev <= signal_prev) && (main_curr > signal_curr) && bullish_momentum;
    bool instant_bearish = (main_prev >= signal_prev) && (main_curr < signal_curr) && bearish_momentum;
    
    //--- Extreme level entries for quick reversals
    bool extreme_buy = main_curr <= ScalpExtremeOversold && bullish_momentum;
    bool extreme_sell = main_curr >= ScalpExtremeOverbought && bearish_momentum;
    
    //--- Execute rapid entries
    if(instant_bullish || extreme_buy)
    {
        OpenScalpTrade(ORDER_TYPE_BUY, "FastBuy");
        tick_counter = 0; // Reset counter
    }
    else if(instant_bearish || extreme_sell)
    {
        OpenScalpTrade(ORDER_TYPE_SELL, "FastSell");
        tick_counter = 0; // Reset counter
    }
}

//+------------------------------------------------------------------+
//| Execute standard scalping logic                                |
//+------------------------------------------------------------------+
void ExecuteStandardScalpingLogic()
{
    double main_curr = stoch_scalp_main[0];
    double signal_curr = stoch_scalp_signal[0];
    double main_prev = stoch_scalp_main[1];
    double signal_prev = stoch_scalp_signal[1];
    
    //--- Standard scalping signals
    bool scalp_buy_signal = (main_prev <= signal_prev) && (main_curr > signal_curr) && 
                           (main_curr <= ScalpOversold);
                           
    bool scalp_sell_signal = (main_prev >= signal_prev) && (main_curr < signal_curr) && 
                            (main_curr >= ScalpOverbought);
    
    //--- Execute scalping trades
    if(scalp_buy_signal)
    {
        if(CloseOnOppositeSignal) CloseScalpTradesOfType(ORDER_TYPE_SELL);
        OpenScalpTrade(ORDER_TYPE_BUY, "ScalpBuy");
    }
    else if(scalp_sell_signal)
    {
        if(CloseOnOppositeSignal) CloseScalpTradesOfType(ORDER_TYPE_BUY);
        OpenScalpTrade(ORDER_TYPE_SELL, "ScalpSell");
    }
}

//+------------------------------------------------------------------+
//| Open scalping trade with micro-management                      |
//+------------------------------------------------------------------+
bool OpenScalpTrade(ENUM_ORDER_TYPE order_type, string signal_type)
{
    double price, sl = 0, tp = 0;
    string comment = "Scalp_" + signal_type;
    
    if(order_type == ORDER_TYPE_BUY)
    {
        price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
        if(UseMicroTakeProfit)
        {
            tp = price + MicroTPPoints * _Point;
            sl = price - MicroSLPoints * _Point;
        }
    }
    else
    {
        price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
        if(UseMicroTakeProfit)
        {
            tp = price - MicroTPPoints * _Point;
            sl = price + MicroSLPoints * _Point;
        }
    }
    
    bool result = false;
    if(order_type == ORDER_TYPE_BUY)
        result = trade.Buy(current_scalp_lot, _Symbol, price, sl, tp, comment);
    else
        result = trade.Sell(current_scalp_lot, _Symbol, price, sl, tp, comment);
    
    if(result)
    {
        Print("SCALP ", signal_type, " opened: Price=", DoubleToString(price, _Digits), 
              " Lot=", DoubleToString(current_scalp_lot, 3));
              
        //--- Check if we need to activate rapid recovery
        if(scalp_session_profit < -ScalpLossThreshold && UseQuickRecovery)
        {
            ActivateRapidRecovery(price, order_type);
        }
    }
    else
    {
        Print("ERROR opening scalp trade: ", trade.ResultRetcode());
    }
    
    return result;
}

//+------------------------------------------------------------------+
//| Activate rapid recovery mode                                   |
//+------------------------------------------------------------------+
void ActivateRapidRecovery(double entry_price, ENUM_ORDER_TYPE original_type)
{
    if(!in_rapid_recovery)
    {
        in_rapid_recovery = true;
        recovery_entry_price = entry_price;
        recovery_count = 0;
        current_scalp_lot *= RapidRecoveryMultiplier;
        
        Print("RAPID RECOVERY ACTIVATED - New lot size: ", DoubleToString(current_scalp_lot, 3));
    }
}

//+------------------------------------------------------------------+
//| Handle rapid recovery logic                                     |
//+------------------------------------------------------------------+
void HandleRapidRecovery()
{
    if(recovery_count >= MaxRecoveryTrades) return;
    
    double current_loss = scalp_session_profit;
    
    if(current_loss <= -(ScalpLossThreshold * RecoverySpeedFactor))
    {
        //--- Open counter-trend recovery trade
        double main_curr = stoch_scalp_main[0];
        
        if(main_curr <= ScalpExtremeOversold)
        {
            OpenScalpTrade(ORDER_TYPE_BUY, "RecoveryBuy");
            recovery_count++;
        }
        else if(main_curr >= ScalpExtremeOverbought)
        {
            OpenScalpTrade(ORDER_TYPE_SELL, "RecoverySell");
            recovery_count++;
        }
    }
    
    //--- Exit recovery mode if profitable
    if(current_loss >= -0.10) // Small loss acceptable
    {
        ResetScalpingState();
        Print("RAPID RECOVERY COMPLETED");
    }
}

//+------------------------------------------------------------------+
//| Calculate scalping profit                                       |
//+------------------------------------------------------------------+
double CalculateScalpProfit()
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
//| Count scalping trades                                           |
//+------------------------------------------------------------------+
int CountScalpTrades()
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
//| Close scalping trades of specific type                         |
//+------------------------------------------------------------------+
void CloseScalpTradesOfType(ENUM_ORDER_TYPE close_type)
{
    for(int i = PositionsTotal() - 1; i >= 0; i--)
    {
        if(PositionGetTicket(i) > 0)
        {
            if(PositionGetInteger(POSITION_MAGIC) == MagicNumber && 
               PositionGetString(POSITION_SYMBOL) == _Symbol)
            {
                ENUM_POSITION_TYPE pos_type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
                
                if((close_type == ORDER_TYPE_BUY && pos_type == POSITION_TYPE_BUY) ||
                   (close_type == ORDER_TYPE_SELL && pos_type == POSITION_TYPE_SELL))
                {
                    ulong ticket = PositionGetInteger(POSITION_TICKET);
                    trade.PositionClose(ticket);
                }
            }
        }
    }
}

//+------------------------------------------------------------------+
//| Close all scalping trades                                      |
//+------------------------------------------------------------------+
void CloseAllScalpTrades(string reason)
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
    
    Print("All scalp trades closed: ", reason);
}

//+------------------------------------------------------------------+
//| Reset scalping state                                           |
//+------------------------------------------------------------------+
void ResetScalpingState()
{
    current_scalp_lot = ScalpLotSize;
    in_rapid_recovery = false;
    recovery_count = 0;
    recovery_entry_price = 0;
    tick_counter = 0;
}

//+------------------------------------------------------------------+
//| Validate scalping parameters                                   |
//+------------------------------------------------------------------+
bool ValidateScalpingParameters()
{
    if(ScalpLotSize <= 0)
    {
        Print("ERROR: Invalid ScalpLotSize");
        return false;
    }
    
    if(QuickProfitTarget <= 0 || ScalpLossThreshold <= 0)
    {
        Print("ERROR: Invalid profit/loss thresholds");
        return false;
    }
    
    if(ScalpStochK < 1 || ScalpStochD < 1)
    {
        Print("ERROR: Invalid scalping stochastic parameters");
        return false;
    }
    
    return true;
}

//+------------------------------------------------------------------+
//| Print scalping initialization info                             |
//+------------------------------------------------------------------+
void PrintScalpingInitInfo()
{
    Print("===============================================");
    Print("StochasticScalper EA Initialized");
    Print("Symbol: ", _Symbol);
    Print("Scalp Lot: ", ScalpLotSize);
    Print("Quick Target: $", QuickProfitTarget);
    Print("Loss Threshold: $", ScalpLossThreshold);
    Print("Scalp Stoch: K=", ScalpStochK, " D=", ScalpStochD);
    Print("Tick Scalping: ", UseTickScalping ? "ON" : "OFF");
    Print("Micro TP/SL: ", UseMicroTakeProfit ? "ON" : "OFF");
    Print("===============================================");
}

//+------------------------------------------------------------------+
//| Update scalping display                                        |
//+------------------------------------------------------------------+
void UpdateScalpingDisplay()
{
    string display = "";
    display += "=== StochasticScalper EA ===\n";
    display += "Scalp P&L: $" + DoubleToString(scalp_session_profit, 3) + " / $" + DoubleToString(QuickProfitTarget, 2) + "\n";
    display += "Trades: " + IntegerToString(CountScalpTrades()) + " / " + IntegerToString(MaxScalpTrades) + "\n";
    display += "Current Lot: " + DoubleToString(current_scalp_lot, 3) + "\n";
    
    if(ArraySize(stoch_scalp_main) > 0)
    {
        display += "Scalp Stoch: " + DoubleToString(stoch_scalp_main[0], 1) + " / " + DoubleToString(stoch_scalp_signal[0], 1) + "\n";
    }
    
    display += "Momentum: ";
    if(bullish_momentum) display += "BULLISH";
    else if(bearish_momentum) display += "BEARISH";
    else display += "NEUTRAL";
    display += "\n";
    
    if(in_rapid_recovery)
        display += "RAPID RECOVERY MODE (Step: " + IntegerToString(recovery_count) + ")";
    else
        display += "Normal Scalping Mode";
    
    Comment(display);
}

//+------------------------------------------------------------------+
//| Timer event for display updates                                |
//+------------------------------------------------------------------+
void OnTimer()
{
    UpdateScalpingDisplay();
}