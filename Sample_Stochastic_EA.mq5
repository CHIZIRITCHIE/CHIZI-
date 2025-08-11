//+------------------------------------------------------------------+
//|                             Sample_Stochastic_EA.mq5 |
//|                        Copyright 2025, Emergent Trading System |
//|                                   Generated Expert Advisor |
//+------------------------------------------------------------------+
#property copyright "Generated Expert Advisor"
#property version   "1.00"
#property strict

// Input Parameters
input double   InitialLotSize = 0.001;      // Initial Lot Size
input double   ProfitTarget = 2.0;           // Profit Target ($)
input double   LossThreshold = 2.0;         // Loss Threshold ($)
input int      StochK = 14;                 // Stochastic %K Period
input int      StochD = 3;                  // Stochastic %D Period  
input int      StochSlowing = 3;            // Stochastic Slowing
input int      MaxTrades = 10;              // Maximum Open Trades
input int      MagicNumber = 123456;        // Magic Number

// Global Variables
double CurrentLotSize;
bool TradingEnabled = true;
double InitialBuyPrice = 0;
double InitialSellPrice = 0;
bool BuySequenceActive = false;
bool SellSequenceActive = false;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
    CurrentLotSize = InitialLotSize;
    Print("Expert Advisor initialized successfully");
    Print("Initial Lot Size: ", InitialLotSize);
    Print("Profit Target: $", ProfitTarget);
    Print("Loss Threshold: $", LossThreshold);
    return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
    Print("Expert Advisor deinitialized");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
    if(!TradingEnabled) return;
    
    // Check if it's a new candle
    static datetime lastCandle = 0;
    datetime currentCandle = iTime(Symbol(), PERIOD_CURRENT, 0);
    
    if(currentCandle == lastCandle) return;
    lastCandle = currentCandle;
    
    // Calculate total profit
    double totalProfit = CalculateTotalProfit();
    
    // Close all trades if profit target reached
    if(totalProfit >= ProfitTarget)
    {
        CloseAllTrades();
        ResetStrategy();
        return;
    }
    
    // Get Stochastic values
    double stochMain = iStochastic(Symbol(), PERIOD_CURRENT, StochK, StochD, StochSlowing, MODE_SMA, STO_LOWHIGH, MODE_MAIN, 0);
    double stochSignal = iStochastic(Symbol(), PERIOD_CURRENT, StochK, StochD, StochSlowing, MODE_SMA, STO_LOWHIGH, MODE_SIGNAL, 0);
    
    // Count current trades
    int totalTrades = CountTrades();
    
    if(totalTrades >= MaxTrades) return;
    
    // Trading Logic
    if(!BuySequenceActive && !SellSequenceActive)
    {
        // Initial entry conditions
        if(stochMain > stochSignal)
        {
            OpenBuyTrade();
        }
        else if(stochMain < stochSignal)
        {
            OpenSellTrade();
        }
    }
    else
    {
        // Handle existing sequences
        HandleTradeSequence();
    }
}

//+------------------------------------------------------------------+
//| Open Buy Trade                                                   |
//+------------------------------------------------------------------+
void OpenBuyTrade()
{
    double ask = SymbolInfoDouble(Symbol(), SYMBOL_ASK);
    
    int ticket = OrderSend(Symbol(), OP_BUY, CurrentLotSize, ask, 3, 0, 0, 
                          "Stoch EA Buy", MagicNumber, 0, clrGreen);
    
    if(ticket > 0)
    {
        if(!BuySequenceActive)
        {
            InitialBuyPrice = ask;
            BuySequenceActive = true;
            CurrentLotSize = InitialLotSize;
        }
        Print("Buy trade opened: Ticket=", ticket, " Lot=", CurrentLotSize, " Price=", ask);
    }
    else
    {
        Print("Error opening buy trade: ", GetLastError());
    }
}

//+------------------------------------------------------------------+
//| Open Sell Trade                                                  |
//+------------------------------------------------------------------+
void OpenSellTrade()
{
    double bid = SymbolInfoDouble(Symbol(), SYMBOL_BID);
    
    int ticket = OrderSend(Symbol(), OP_SELL, CurrentLotSize, bid, 3, 0, 0, 
                          "Stoch EA Sell", MagicNumber, 0, clrRed);
    
    if(ticket > 0)
    {
        if(!SellSequenceActive)
        {
            InitialSellPrice = bid;
            SellSequenceActive = true;
            CurrentLotSize = InitialLotSize;
        }
        Print("Sell trade opened: Ticket=", ticket, " Lot=", CurrentLotSize, " Price=", bid);
    }
    else
    {
        Print("Error opening sell trade: ", GetLastError());
    }
}

//+------------------------------------------------------------------+
//| Handle Trade Sequence Logic                                      |
//+------------------------------------------------------------------+
void HandleTradeSequence()
{
    double currentPrice = SymbolInfoDouble(Symbol(), SYMBOL_BID);
    
    if(BuySequenceActive)
    {
        // Check if price dropped below loss threshold
        if((InitialBuyPrice - currentPrice) * 100000 >= LossThreshold)
        {
            CurrentLotSize *= 2;  // Double lot size
            OpenSellTrade();     // Open counter trade
        }
        // Check if price moved back above initial buy price
        else if(currentPrice > InitialBuyPrice)
        {
            CurrentLotSize *= 2;
            OpenBuyTrade();
        }
    }
    
    if(SellSequenceActive)
    {
        // Check if price rose above loss threshold
        if((currentPrice - InitialSellPrice) * 100000 >= LossThreshold)
        {
            CurrentLotSize *= 2;  // Double lot size
            OpenBuyTrade();      // Open counter trade
        }
        // Check if price moved back below initial sell price
        else if(currentPrice < InitialSellPrice)
        {
            CurrentLotSize *= 2;
            OpenSellTrade();
        }
    }
}

//+------------------------------------------------------------------+
//| Calculate Total Profit                                           |
//+------------------------------------------------------------------+
double CalculateTotalProfit()
{
    double totalProfit = 0.0;
    
    for(int i = 0; i < OrdersTotal(); i++)
    {
        if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
        {
            if(OrderMagicNumber() == MagicNumber && OrderSymbol() == Symbol())
            {
                totalProfit += OrderProfit() + OrderSwap() + OrderCommission();
            }
        }
    }
    
    return totalProfit;
}

//+------------------------------------------------------------------+
//| Count Trades                                                     |
//+------------------------------------------------------------------+
int CountTrades()
{
    int count = 0;
    
    for(int i = 0; i < OrdersTotal(); i++)
    {
        if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
        {
            if(OrderMagicNumber() == MagicNumber && OrderSymbol() == Symbol())
            {
                count++;
            }
        }
    }
    
    return count;
}

//+------------------------------------------------------------------+
//| Close All Trades                                                 |
//+------------------------------------------------------------------+
void CloseAllTrades()
{
    for(int i = OrdersTotal() - 1; i >= 0; i--)
    {
        if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
        {
            if(OrderMagicNumber() == MagicNumber && OrderSymbol() == Symbol())
            {
                if(OrderType() == OP_BUY)
                {
                    OrderClose(OrderTicket(), OrderLots(), SymbolInfoDouble(Symbol(), SYMBOL_BID), 3, clrYellow);
                }
                else if(OrderType() == OP_SELL)
                {
                    OrderClose(OrderTicket(), OrderLots(), SymbolInfoDouble(Symbol(), SYMBOL_ASK), 3, clrYellow);
                }
            }
        }
    }
    
    Print("All trades closed. Total profit: $", CalculateTotalProfit());
}

//+------------------------------------------------------------------+
//| Reset Strategy                                                   |
//+------------------------------------------------------------------+
void ResetStrategy()
{
    CurrentLotSize = InitialLotSize;
    InitialBuyPrice = 0;
    InitialSellPrice = 0;
    BuySequenceActive = false;
    SellSequenceActive = false;
    Print("Strategy reset. Ready for new entry signals.");
}