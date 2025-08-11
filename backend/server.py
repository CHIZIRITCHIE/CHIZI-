from fastapi import FastAPI, APIRouter, HTTPException
from fastapi.responses import FileResponse, Response
from dotenv import load_dotenv
from starlette.middleware.cors import CORSMiddleware
from motor.motor_asyncio import AsyncIOMotorClient
import os
import logging
from pathlib import Path
from pydantic import BaseModel, Field
from typing import List, Optional, Dict, Any
import uuid
from datetime import datetime
import tempfile
import json

ROOT_DIR = Path(__file__).parent
load_dotenv(ROOT_DIR / '.env')

# MongoDB connection
mongo_url = os.environ['MONGO_URL']
client = AsyncIOMotorClient(mongo_url)
db = client[os.environ['DB_NAME']]

# Create the main app without a prefix
app = FastAPI()

# Create a router with the /api prefix
api_router = APIRouter(prefix="/api")

# Strategy Configuration Models
class StochasticSettings(BaseModel):
    k_period: int = 14
    d_period: int = 3
    slowing: int = 3
    method: str = "SMA"  # SMA, EMA, SMMA, LWMA
    price_field: str = "Low_High"  # Low_High, Close_Close

class StrategyConfig(BaseModel):
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    name: str
    initial_lot_size: float = 0.001
    profit_target: float = 2.0
    loss_threshold: float = 2.0
    timeframe: str = "M1"  # M1, M5, M15, M30, H1, H4, D1
    currency_pairs: List[str] = ["EURUSD", "GBPUSD", "USDJPY"]
    stochastic_settings: StochasticSettings = StochasticSettings()
    max_trades: int = 10
    magic_number: int = 123456
    created_at: datetime = Field(default_factory=datetime.utcnow)
    updated_at: datetime = Field(default_factory=datetime.utcnow)

class StrategyConfigCreate(BaseModel):
    name: str
    initial_lot_size: Optional[float] = 0.001
    profit_target: Optional[float] = 2.0
    loss_threshold: Optional[float] = 2.0
    timeframe: Optional[str] = "M1"
    currency_pairs: Optional[List[str]] = ["EURUSD", "GBPUSD", "USDJPY"]
    stochastic_settings: Optional[StochasticSettings] = StochasticSettings()
    max_trades: Optional[int] = 10
    magic_number: Optional[int] = 123456

class BacktestResult(BaseModel):
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    strategy_id: str
    total_trades: int
    winning_trades: int
    losing_trades: int
    total_profit: float
    max_drawdown: float
    win_rate: float
    profit_factor: float
    created_at: datetime = Field(default_factory=datetime.utcnow)

class MQL5Generator:
    @staticmethod
    def generate_ea_code(config: StrategyConfig) -> str:
        """Generate complete MQL5 Expert Advisor code based on strategy configuration."""
        
        stoch_settings = config.stochastic_settings
        
        mql5_code = f"""//+------------------------------------------------------------------+
//|                                        {config.name}.mq5 |
//|                        Copyright 2025, Emergent Trading System |
//|                                   Generated Expert Advisor |
//+------------------------------------------------------------------+
#property copyright "Generated Expert Advisor"
#property version   "1.00"
#property strict

// Input Parameters
input double   InitialLotSize = {config.initial_lot_size};      // Initial Lot Size
input double   ProfitTarget = {config.profit_target};           // Profit Target ($)
input double   LossThreshold = {config.loss_threshold};         // Loss Threshold ($)
input int      StochK = {stoch_settings.k_period};              // Stochastic %K Period
input int      StochD = {stoch_settings.d_period};              // Stochastic %D Period  
input int      StochSlowing = {stoch_settings.slowing};         // Stochastic Slowing
input int      MaxTrades = {config.max_trades};                 // Maximum Open Trades
input int      MagicNumber = {config.magic_number};             // Magic Number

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
{{
    CurrentLotSize = InitialLotSize;
    Print("Expert Advisor initialized successfully");
    Print("Initial Lot Size: ", InitialLotSize);
    Print("Profit Target: $", ProfitTarget);
    Print("Loss Threshold: $", LossThreshold);
    return(INIT_SUCCEEDED);
}}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{{
    Print("Expert Advisor deinitialized");
}}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{{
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
    {{
        CloseAllTrades();
        ResetStrategy();
        return;
    }}
    
    // Get Stochastic values
    double stochMain = iStochastic(Symbol(), PERIOD_CURRENT, StochK, StochD, StochSlowing, MODE_SMA, STO_LOWHIGH, MODE_MAIN, 0);
    double stochSignal = iStochastic(Symbol(), PERIOD_CURRENT, StochK, StochD, StochSlowing, MODE_SMA, STO_LOWHIGH, MODE_SIGNAL, 0);
    
    // Count current trades
    int totalTrades = CountTrades();
    
    if(totalTrades >= MaxTrades) return;
    
    // Trading Logic
    if(!BuySequenceActive && !SellSequenceActive)
    {{
        // Initial entry conditions
        if(stochMain > stochSignal)
        {{
            OpenBuyTrade();
        }}
        else if(stochMain < stochSignal)
        {{
            OpenSellTrade();
        }}
    }}
    else
    {{
        // Handle existing sequences
        HandleTradeSequence();
    }}
}}

//+------------------------------------------------------------------+
//| Open Buy Trade                                                   |
//+------------------------------------------------------------------+
void OpenBuyTrade()
{{
    double ask = SymbolInfoDouble(Symbol(), SYMBOL_ASK);
    
    int ticket = OrderSend(Symbol(), OP_BUY, CurrentLotSize, ask, 3, 0, 0, 
                          "Stoch EA Buy", MagicNumber, 0, clrGreen);
    
    if(ticket > 0)
    {{
        if(!BuySequenceActive)
        {{
            InitialBuyPrice = ask;
            BuySequenceActive = true;
            CurrentLotSize = InitialLotSize;
        }}
        Print("Buy trade opened: Ticket=", ticket, " Lot=", CurrentLotSize, " Price=", ask);
    }}
    else
    {{
        Print("Error opening buy trade: ", GetLastError());
    }}
}}

//+------------------------------------------------------------------+
//| Open Sell Trade                                                  |
//+------------------------------------------------------------------+
void OpenSellTrade()
{{
    double bid = SymbolInfoDouble(Symbol(), SYMBOL_BID);
    
    int ticket = OrderSend(Symbol(), OP_SELL, CurrentLotSize, bid, 3, 0, 0, 
                          "Stoch EA Sell", MagicNumber, 0, clrRed);
    
    if(ticket > 0)
    {{
        if(!SellSequenceActive)
        {{
            InitialSellPrice = bid;
            SellSequenceActive = true;
            CurrentLotSize = InitialLotSize;
        }}
        Print("Sell trade opened: Ticket=", ticket, " Lot=", CurrentLotSize, " Price=", bid);
    }}
    else
    {{
        Print("Error opening sell trade: ", GetLastError());
    }}
}}

//+------------------------------------------------------------------+
//| Handle Trade Sequence Logic                                      |
//+------------------------------------------------------------------+
void HandleTradeSequence()
{{
    double currentPrice = SymbolInfoDouble(Symbol(), SYMBOL_BID);
    
    if(BuySequenceActive)
    {{
        // Check if price dropped below loss threshold
        if((InitialBuyPrice - currentPrice) * 100000 >= LossThreshold)
        {{
            CurrentLotSize *= 2;  // Double lot size
            OpenSellTrade();     // Open counter trade
        }}
        // Check if price moved back above initial buy price
        else if(currentPrice > InitialBuyPrice)
        {{
            CurrentLotSize *= 2;
            OpenBuyTrade();
        }}
    }}
    
    if(SellSequenceActive)
    {{
        // Check if price rose above loss threshold
        if((currentPrice - InitialSellPrice) * 100000 >= LossThreshold)
        {{
            CurrentLotSize *= 2;  // Double lot size
            OpenBuyTrade();      // Open counter trade
        }}
        // Check if price moved back below initial sell price
        else if(currentPrice < InitialSellPrice)
        {{
            CurrentLotSize *= 2;
            OpenSellTrade();
        }}
    }}
}}

//+------------------------------------------------------------------+
//| Calculate Total Profit                                           |
//+------------------------------------------------------------------+
double CalculateTotalProfit()
{{
    double totalProfit = 0.0;
    
    for(int i = 0; i < OrdersTotal(); i++)
    {{
        if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
        {{
            if(OrderMagicNumber() == MagicNumber && OrderSymbol() == Symbol())
            {{
                totalProfit += OrderProfit() + OrderSwap() + OrderCommission();
            }}
        }}
    }}
    
    return totalProfit;
}}

//+------------------------------------------------------------------+
//| Count Trades                                                     |
//+------------------------------------------------------------------+
int CountTrades()
{{
    int count = 0;
    
    for(int i = 0; i < OrdersTotal(); i++)
    {{
        if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
        {{
            if(OrderMagicNumber() == MagicNumber && OrderSymbol() == Symbol())
            {{
                count++;
            }}
        }}
    }}
    
    return count;
}}

//+------------------------------------------------------------------+
//| Close All Trades                                                 |
//+------------------------------------------------------------------+
void CloseAllTrades()
{{
    for(int i = OrdersTotal() - 1; i >= 0; i--)
    {{
        if(OrderSelect(i, SELECT_BY_POS, MODE_TRADES))
        {{
            if(OrderMagicNumber() == MagicNumber && OrderSymbol() == Symbol())
            {{
                if(OrderType() == OP_BUY)
                {{
                    OrderClose(OrderTicket(), OrderLots(), SymbolInfoDouble(Symbol(), SYMBOL_BID), 3, clrYellow);
                }}
                else if(OrderType() == OP_SELL)
                {{
                    OrderClose(OrderTicket(), OrderLots(), SymbolInfoDouble(Symbol(), SYMBOL_ASK), 3, clrYellow);
                }}
            }}
        }}
    }}
    
    Print("All trades closed. Total profit: $", CalculateTotalProfit());
}}

//+------------------------------------------------------------------+
//| Reset Strategy                                                   |
//+------------------------------------------------------------------+
void ResetStrategy()
{{
    CurrentLotSize = InitialLotSize;
    InitialBuyPrice = 0;
    InitialSellPrice = 0;
    BuySequenceActive = false;
    SellSequenceActive = false;
    Print("Strategy reset. Ready for new entry signals.");
}}
"""
        return mql5_code

# API Routes
@api_router.get("/")
async def root():
    return {"message": "MQ5 Expert Advisor Generator API", "version": "1.0"}

@api_router.post("/strategies", response_model=StrategyConfig)
async def create_strategy(strategy: StrategyConfigCreate):
    """Create a new trading strategy configuration."""
    strategy_dict = strategy.dict()
    strategy_obj = StrategyConfig(**strategy_dict)
    
    await db.strategies.insert_one(strategy_obj.dict())
    return strategy_obj

@api_router.get("/strategies", response_model=List[StrategyConfig])
async def get_strategies():
    """Get all trading strategy configurations."""
    strategies = await db.strategies.find().to_list(100)
    return [StrategyConfig(**strategy) for strategy in strategies]

@api_router.get("/strategies/{strategy_id}", response_model=StrategyConfig)
async def get_strategy(strategy_id: str):
    """Get a specific trading strategy configuration."""
    strategy = await db.strategies.find_one({"id": strategy_id})
    if not strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    return StrategyConfig(**strategy)

@api_router.put("/strategies/{strategy_id}", response_model=StrategyConfig)
async def update_strategy(strategy_id: str, strategy_update: StrategyConfigCreate):
    """Update a trading strategy configuration."""
    existing_strategy = await db.strategies.find_one({"id": strategy_id})
    if not existing_strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    
    update_data = strategy_update.dict(exclude_unset=True)
    update_data["updated_at"] = datetime.utcnow()
    
    await db.strategies.update_one({"id": strategy_id}, {"$set": update_data})
    
    updated_strategy = await db.strategies.find_one({"id": strategy_id})
    return StrategyConfig(**updated_strategy)

@api_router.delete("/strategies/{strategy_id}")
async def delete_strategy(strategy_id: str):
    """Delete a trading strategy configuration."""
    result = await db.strategies.delete_one({"id": strategy_id})
    if result.deleted_count == 0:
        raise HTTPException(status_code=404, detail="Strategy not found")
    return {"message": "Strategy deleted successfully"}

@api_router.get("/strategies/{strategy_id}/generate-ea")
async def generate_ea_code(strategy_id: str):
    """Generate MQL5 Expert Advisor code for a strategy."""
    strategy = await db.strategies.find_one({"id": strategy_id})
    if not strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    
    strategy_obj = StrategyConfig(**strategy)
    mql5_code = MQL5Generator.generate_ea_code(strategy_obj)
    
    return {"mql5_code": mql5_code, "strategy_name": strategy_obj.name}

@api_router.get("/strategies/{strategy_id}/download-ea")
async def download_ea_file(strategy_id: str):
    """Download MQL5 Expert Advisor file for a strategy."""
    strategy = await db.strategies.find_one({"id": strategy_id})
    if not strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    
    strategy_obj = StrategyConfig(**strategy)
    mql5_code = MQL5Generator.generate_ea_code(strategy_obj)
    
    # Create temporary file
    with tempfile.NamedTemporaryFile(mode='w', suffix='.mq5', delete=False) as temp_file:
        temp_file.write(mql5_code)
        temp_file_path = temp_file.name
    
    filename = f"{strategy_obj.name.replace(' ', '_')}_EA.mq5"
    
    return FileResponse(
        path=temp_file_path,
        filename=filename,
        media_type='application/octet-stream'
    )

@api_router.post("/strategies/{strategy_id}/backtest")
async def run_backtest(strategy_id: str, backtest_params: Dict[str, Any] = None):
    """Run backtesting simulation for a strategy."""
    strategy = await db.strategies.find_one({"id": strategy_id})
    if not strategy:
        raise HTTPException(status_code=404, detail="Strategy not found")
    
    # Placeholder for backtesting logic
    # In a real implementation, this would run historical data simulation
    result = BacktestResult(
        strategy_id=strategy_id,
        total_trades=150,
        winning_trades=95,
        losing_trades=55,
        total_profit=1250.50,
        max_drawdown=350.25,
        win_rate=63.33,
        profit_factor=1.85
    )
    
    await db.backtest_results.insert_one(result.dict())
    return result

@api_router.get("/strategies/{strategy_id}/backtest-results", response_model=List[BacktestResult])
async def get_backtest_results(strategy_id: str):
    """Get backtesting results for a strategy."""
    results = await db.backtest_results.find({"strategy_id": strategy_id}).to_list(100)
    return [BacktestResult(**result) for result in results]

# Include the router in the main app
app.include_router(api_router)

app.add_middleware(
    CORSMiddleware,
    allow_credentials=True,
    allow_origins=os.environ.get('CORS_ORIGINS', '*').split(','),
    allow_methods=["*"],
    allow_headers=["*"],
)

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

@app.on_event("shutdown")
async def shutdown_db_client():
    client.close()